
const API_URL = "https://script.google.com/macros/s/AKfycbxq4tqqJwFDUVMrVa428M9UduckaJr-H7DLi_nivCpo29l4LiQvaar1nP1nynpkTWBh/exec";

const $ = (id) => document.getElementById(id);

const form = $("eventForm");
const saveButton = $("saveButton");
const reportMonth = $("reportMonth");

let allEvents = [];
let loading = false;

function localDateTime() {
  const now = new Date();
  const date = [
    now.getFullYear(),
    String(now.getMonth() + 1).padStart(2, "0"),
    String(now.getDate()).padStart(2, "0")
  ].join("-");
  const time = [
    String(now.getHours()).padStart(2, "0"),
    String(now.getMinutes()).padStart(2, "0")
  ].join(":");
  return { date, time };
}

function setConnection(status, message) {
  $("connectionDot").className = status;
  $("connectionText").textContent = message;
}

function showMessage(message, type) {
  const box = $("formMessage");
  box.textContent = message;
  box.className = "form-message " + type;
}

function jsonp(params) {
  return new Promise((resolve, reject) => {
    const callbackName = "falcoCallback_" + Date.now() + "_" +
      Math.floor(Math.random() * 100000);

    const script = document.createElement("script");
    const query = new URLSearchParams({
      ...params,
      callback: callbackName
    });

    const cleanup = () => {
      clearTimeout(timeout);
      script.remove();
      delete window[callbackName];
    };

    const timeout = setTimeout(() => {
      cleanup();
      reject(new Error("انتهت مهلة الاتصال. حاول مرة أخرى."));
    }, 20000);

    window[callbackName] = (data) => {
      cleanup();
      if (data && data.ok) {
        resolve(data);
      } else {
        reject(new Error(data?.error || "حدث خطأ أثناء تنفيذ الطلب."));
      }
    };

    script.onerror = () => {
      cleanup();
      reject(new Error("تعذر الاتصال بالخادم. تحقق من الإنترنت."));
    };

    script.src = API_URL + "?" + query.toString();
    document.body.appendChild(script);
  });
}

function formatNumber(value) {
  return Number(value || 0).toFixed(2);
}

function formatDate(date) {
  if (!date) return "";
  const parts = date.split("-");
  if (parts.length !== 3) return date;
  return `${parts[2]}/${parts[1]}/${parts[0]}`;
}

function updateSummary(summary, events) {
  let run = 0;
  let stop = 0;
  let elapsed = 0;

  summary.forEach(day => {
    run += Number(day.runHours || 0);
    stop += Number(day.stopHours || 0);
    elapsed += Number(day.elapsedHours || 0);
  });

  const percent = elapsed > 0 ? (run / elapsed) * 100 : 0;

  $("runHours").textContent = formatNumber(run);
  $("stopHours").textContent = formatNumber(stop);
  $("runPercent").textContent = percent.toFixed(1) + "%";
  $("eventCount").textContent = events.length;

  $("elapsedHours").textContent = formatNumber(elapsed) + " ساعة";
  $("summaryRun").textContent = formatNumber(run) + " ساعة";
  $("summaryStop").textContent = formatNumber(stop) + " ساعة";
  $("progressPercent").textContent = percent.toFixed(1) + "%";
  $("runProgress").style.width = Math.min(100, percent) + "%";
}

function renderEvents(events) {
  const tbody = $("eventsTable");
  tbody.replaceChildren();

  $("logCount").textContent = events.length + " حركة";

  if (!events.length) {
    const row = document.createElement("tr");
    const cell = document.createElement("td");
    cell.colSpan = 5;
    cell.className = "empty-state";
    cell.textContent = "لا توجد حركات مسجلة في هذا الشهر حتى الآن.";
    row.appendChild(cell);
    tbody.appendChild(row);
    return;
  }

  [...events].sort((a, b) =>
    (b.date + b.time).localeCompare(a.date + a.time)
  ).forEach(event => {
    const row = document.createElement("tr");

    const values = [
      formatDate(event.date),
      event.time,
      event.operator || "—"
    ];

    values.forEach(value => {
      const cell = document.createElement("td");
      cell.textContent = value;
      row.appendChild(cell);
    });

    const typeCell = document.createElement("td");
    typeCell.textContent = event.type;
    typeCell.className =
      event.type === "تشغيل" ? "status-start" : "status-stop";
    row.appendChild(typeCell);

    const detailsCell = document.createElement("td");
    detailsCell.textContent =
      [event.reason, event.notes].filter(Boolean).join(" - ") || "—";
    row.appendChild(detailsCell);

    tbody.appendChild(row);
  });
}

async function loadData() {
  if (loading) return;
  loading = true;
  setConnection("", "جارٍ تحديث البيانات...");

  try {
    const month = reportMonth.value;
    const data = await jsonp({
      action: "getData",
      month
    });

    allEvents = data.events || [];

    const monthEvents = allEvents.filter(event =>
      String(event.date).startsWith(month)
    );

    updateSummary(data.summary || [], monthEvents);
    renderEvents(monthEvents);

    if (data.sheetUrl) {
      $("sheetLink").href = data.sheetUrl;
    }

    setConnection("online", "متصل بالشيت");
  } catch (error) {
    setConnection("offline", "غير متصل");
    showMessage(error.message, "error");
    $("eventsTable").innerHTML =
      '<tr><td colspan="5" class="empty-state">تعذر تحميل البيانات. اضغط تحديث البيانات للمحاولة مجددًا.</td></tr>';
  } finally {
    loading = false;
  }
}

function updateReasonVisibility() {
  const type = document.querySelector('input[name="type"]:checked').value;
  const isStop = type === "إيقاف";

  $("reasonGroup").classList.toggle("hidden", !isStop);
  $("reason").required = isStop;
  if (!isStop) $("reason").value = "";
}

document.querySelectorAll('input[name="type"]').forEach(input => {
  input.addEventListener("change", updateReasonVisibility);
});

form.addEventListener("submit", async (event) => {
  event.preventDefault();

  if (saveButton.disabled) return;

  const type = document.querySelector('input[name="type"]:checked').value;

  const data = {
    station: $("station").value.trim(),
    operator: $("operator").value.trim(),
    type,
    date: $("eventDate").value,
    time: $("eventTime").value,
    reason: $("reason").value,
    notes: $("notes").value.trim()
  };

  if (!data.station || !data.operator || !data.date || !data.time) {
    showMessage("يرجى استكمال جميع البيانات المطلوبة.", "error");
    return;
  }

  if (type === "إيقاف" && !data.reason) {
    showMessage("يرجى اختيار سبب الإيقاف.", "error");
    return;
  }

  saveButton.disabled = true;
  saveButton.textContent = "جارٍ حفظ الحركة...";
  showMessage("يتم إرسال البيانات إلى سجل المحطة...", "");

  try {
    await jsonp({
      action: "saveEvent",
      ...data
    });

    localStorage.setItem("falco_station", data.station);
    localStorage.setItem("falco_operator", data.operator);

    showMessage("تم حفظ الحركة بنجاح ✓", "success");

    $("notes").value = "";
    $("reason").value = "";

    await loadData();
  } catch (error) {
    showMessage(error.message, "error");
  } finally {
    saveButton.disabled = false;
    saveButton.textContent = "حفظ الحركة";
  }
});

reportMonth.addEventListener("change", loadData);
$("refreshButton").addEventListener("click", loadData);

function initialize() {
  const now = localDateTime();

  $("todayDate").textContent = formatDate(now.date);
  $("eventDate").value = now.date;
  $("eventTime").value = now.time;

  reportMonth.value = now.date.slice(0, 7);

  $("station").value = localStorage.getItem("falco_station") || "";
  $("operator").value = localStorage.getItem("falco_operator") || "";

  updateReasonVisibility();
  loadData();
}

initialize();
