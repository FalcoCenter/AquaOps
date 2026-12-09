import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const FalcoApp());

class RunEvent {
  final String type; // start | stop
  final DateTime at;
  final String reason;
  RunEvent(this.type, this.at, [this.reason = '']);
  Map<String, dynamic> toJson() => {
    'type': type, 'at': at.toIso8601String(), 'reason': reason,
  };
  factory RunEvent.fromJson(Map<String, dynamic> j) =>
      RunEvent(j['type'], DateTime.parse(j['at']), j['reason'] ?? '');
}

class FalcoApp extends StatelessWidget {
  const FalcoApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Falco Station Monitor',
    theme: ThemeData(
      useMaterial3: true, colorSchemeSeed: const Color(0xFFB78A32),
      scaffoldBackgroundColor: const Color(0xFFF4F5F7),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF101820), foregroundColor: Colors.white,
      ),
    ),
    home: const Dashboard(),
  );
}

class Dashboard extends StatefulWidget {
  const Dashboard({super.key});
  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  final List<RunEvent> events = [];
  bool loaded = false;
  bool get running => events.isNotEmpty && events.last.type == 'start';

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString('events') ?? '[]';
    final decoded = (jsonDecode(raw) as List)
        .map((e) => RunEvent.fromJson(Map<String, dynamic>.from(e))).toList();
    decoded.sort((a,b) => a.at.compareTo(b.at));
    if (!mounted) return;
    setState(() { events..clear()..addAll(decoded); loaded = true; });
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('events', jsonEncode(events.map((e) => e.toJson()).toList()));
  }

  Future<void> _start() async {
    if (running) return;
    setState(() => events.add(RunEvent('start', DateTime.now())));
    await _save();
  }

  Future<void> _stop() async {
    if (!running) return;
    final reason = await _reasonDialog();
    if (reason == null) return;
    setState(() => events.add(RunEvent('stop', DateTime.now(), reason)));
    await _save();
  }

  Future<String?> _reasonDialog() async {
    final c = TextEditingController();
    String selected = 'توقف مخطط';
    const choices = ['توقف مخطط', 'عطل فني', 'صيانة', 'انقطاع كهرباء',
      'انقطاع مياه', 'أخرى'];
    return showDialog<String>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('سبب التوقف'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        DropdownButtonFormField<String>(
          value: selected, decoration: const InputDecoration(labelText: 'السبب'),
          items: choices.map((x)=>DropdownMenuItem(value:x,child:Text(x))).toList(),
          onChanged: (v) { if (v != null) selected = v; },
        ),
        TextField(controller: c, decoration: const InputDecoration(
          labelText: 'ملاحظات إضافية (اختياري)')),
      ]),
      actions: [
        TextButton(onPressed: ()=>Navigator.pop(ctx), child: const Text('إلغاء')),
        FilledButton(onPressed: ()=>Navigator.pop(ctx,
          selected + (c.text.trim().isEmpty ? '' : ' — ${c.text.trim()}')),
          child: const Text('تأكيد الإيقاف')),
      ],
    ));
  }

  Duration _durationForDay(DateTime day, {required bool wantRunning}) {
    final start = DateTime(day.year, day.month, day.day);
    final end = start.add(const Duration(days: 1));
    DateTime? active;
    Duration total = Duration.zero;
    for (final e in events) {
      if (e.type == 'start') {
        active = e.at;
      } else if (active != null) {
        final a = active.isAfter(start) ? active : start;
        final b = e.at.isBefore(end) ? e.at : end;
        if (b.isAfter(a)) total += b.difference(a);
        active = null;
      }
    }
    if (active != null && wantRunning) {
      final a = active.isAfter(start) ? active : start;
      final now = DateTime.now();
      final b = now.isBefore(end) ? now : end;
      if (b.isAfter(a)) total += b.difference(a);
    }
    return total;
  }

  Duration _runForDay(DateTime d) => _durationForDay(d, wantRunning: true);
  Duration _stopForDay(DateTime d) {
    final total = const Duration(days: 1);
    final run = _runForDay(d);
    return total - run;
  }

  String _fmt(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    return '${h.toString().padLeft(2,'0')}:${m.toString().padLeft(2,'0')}';
  }

  Future<void> _manualEntry() async {
    DateTime from = DateTime.now().subtract(const Duration(hours: 2));
    DateTime to = DateTime.now();
    final reason = TextEditingController(text: 'إدخال يدوي');
    bool valid = true;
    await showDialog(context: context, builder: (ctx) => StatefulBuilder(
      builder: (ctx, setD) => AlertDialog(
        title: const Text('إضافة فترة تشغيل يدوياً'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('حدد بداية التشغيل ونهايته. يمكن أن تمتد الفترة لليوم التالي.'),
          ListTile(title: const Text('من'), subtitle: Text(from.toString().substring(0,16)),
            onTap: () async {
              final d = await showDatePicker(context: ctx, firstDate: DateTime(2020),
                lastDate: DateTime(2100), initialDate: from);
              if (d == null) return;
              final t = await showTimePicker(context: ctx, initialTime: TimeOfDay.fromDateTime(from));
              if (t != null) setD(()=>from=DateTime(d.year,d.month,d.day,t.hour,t.minute));
            }),
          ListTile(title: const Text('إلى'), subtitle: Text(to.toString().substring(0,16)),
            onTap: () async {
              final d = await showDatePicker(context: ctx, firstDate: DateTime(2020),
                lastDate: DateTime(2100), initialDate: to);
              if (d == null) return;
              final t = await showTimePicker(context: ctx, initialTime: TimeOfDay.fromDateTime(to));
              if (t != null) setD(()=>to=DateTime(d.year,d.month,d.day,t.hour,t.minute));
            }),
          TextField(controller: reason, decoration: const InputDecoration(labelText:'ملاحظة')),
          if (!valid) const Text('وقت النهاية يجب أن يكون بعد البداية', style: TextStyle(color:Colors.red)),
        ]),
        actions: [
          TextButton(onPressed: ()=>Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(onPressed: () {
            valid = to.isAfter(from);
            if (!valid) { setD(()=>{}); return; }
            setState(() {
              events.add(RunEvent('start', from, 'إدخال يدوي'));
              events.add(RunEvent('stop', to, reason.text));
              events.sort((a,b)=>a.at.compareTo(b.at));
            });
            _save(); Navigator.pop(ctx);
          }, child: const Text('حفظ الفترة')),
        ],
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final run = _runForDay(today);
    final stop = _stopForDay(today);
    final pct = (run.inSeconds / const Duration(days:1).inSeconds).clamp(0.0,1.0);
    return Scaffold(
      appBar: AppBar(title: const Text('Falco Station Monitor'),
        actions: [IconButton(tooltip:'إضافة فترة يدوية', onPressed:_manualEntry,
          icon: const Icon(Icons.edit_calendar))]),
      body: !loaded ? const Center(child:CircularProgressIndicator()) :
      ListView(padding: const EdgeInsets.all(16), children: [
        Text('متابعة تشغيل المحطة', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height:4),
        Text('اليوم: ${today.year}/${today.month}/${today.day}',
          style: const TextStyle(color:Colors.black54)),
        const SizedBox(height:16),
        Card(child: Padding(padding: const EdgeInsets.all(18), child: Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('إجمالي التشغيل اليوم', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height:8),
            Text(_fmt(run), style: const TextStyle(fontSize:36,fontWeight:FontWeight.bold,
              color:Color(0xFF18834A))),
            const SizedBox(height:12),
            ClipRRect(borderRadius:BorderRadius.circular(20), child: LinearProgressIndicator(
              value:pct, minHeight:12, color:const Color(0xFF18834A),
              backgroundColor:const Color(0xFFE5A3A3))),
            const SizedBox(height:12),
            Row(children:[
              Expanded(child:_metric('تشغيل',_fmt(run),Colors.green)),
              Expanded(child:_metric('توقف',_fmt(stop),Colors.red)),
              Expanded(child:_metric('النسبة','${(pct*100).toStringAsFixed(1)}%',Colors.blue)),
            ]),
          ],
        ))),
        const SizedBox(height:12),
        Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(running ? 'المحطة تعمل حالياً' : 'المحطة متوقفة حالياً',
              textAlign:TextAlign.center, style: const TextStyle(fontSize:18,fontWeight:FontWeight.bold)),
            const SizedBox(height:12),
            FilledButton.icon(onPressed:running?null:_start,
              icon:const Icon(Icons.play_arrow), label:const Text('تسجيل بدء التشغيل'),
              style:FilledButton.styleFrom(backgroundColor:Colors.green)),
            const SizedBox(height:8),
            FilledButton.icon(onPressed:running?_stop:null,
              icon:const Icon(Icons.stop), label:const Text('تسجيل إيقاف المحطة'),
              style:FilledButton.styleFrom(backgroundColor:Colors.red)),
            const SizedBox(height:8),
            OutlinedButton.icon(onPressed:_manualEntry,
              icon:const Icon(Icons.edit_calendar), label:const Text('إضافة فترة يدوية')),
          ],
        ))),
        const SizedBox(height:12),
        Text('آخر السجلات', style:Theme.of(context).textTheme.titleLarge),
        const SizedBox(height:6),
        if (events.isEmpty) const Card(child:Padding(
          padding:EdgeInsets.all(16), child:Text('لا توجد سجلات بعد. ابدأ بتسجيل التشغيل.'))),
        ...events.reversed.take(12).map((e)=>Card(child:ListTile(
          leading:Icon(e.type=='start'?Icons.play_circle:Icons.stop_circle,
            color:e.type=='start'?Colors.green:Colors.red),
          title:Text(e.type=='start'?'بدء تشغيل':'إيقاف'),
          subtitle:Text('${e.at.year}/${e.at.month}/${e.at.day}  ${TimeOfDay.fromDateTime(e.at).format(context)}'
            '${e.reason.isEmpty?'':'\\n${e.reason}'}'),
          isThreeLine:e.reason.isNotEmpty,
        ))),
      ]),
    );
  }

  Widget _metric(String label,String value,Color color)=>Column(children:[
    Text(label,style:const TextStyle(color:Colors.black54)),
    Text(value,style:TextStyle(fontWeight:FontWeight.bold,color:color,fontSize:18)),
  ]);
}
