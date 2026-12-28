/* What it does: Real 12-month visual Egyptian crop calendar backed by crops_meta.json. */
(function () {
  const MONTHS_AR = ["يناير","فبراير","مارس","أبريل","مايو","يونيو","يوليو","أغسطس","سبتمبر","أكتوبر","نوفمبر","ديسمبر"];
  const MONTHS_EN = ["Jan","Feb","Mar","Apr","May","Jun","Jul","Aug","Sep","Oct","Nov","Dec"];
  const CURRENT_MONTH = new Date().getMonth() + 1; // 1..12

  // Approximate Egyptian planting (P), growing (G), and harvest (H) windows by season.
  function monthStatus(season, month) {
    if (season === "winter") {
      if (month === 10 || month === 11) return "plant";
      if (month === 12 || month === 1 || month === 2 || month === 3) return "grow";
      if (month === 4 || month === 5) return "harvest";
      return "";
    }
    if (season === "summer") {
      if (month === 3 || month === 4) return "plant";
      if (month === 5 || month === 6 || month === 7 || month === 8) return "grow";
      if (month === 9 || month === 10) return "harvest";
      return "";
    }
    // year_round
    if (month === 2 || month === 9) return "plant";
    if (month === 6 || month === 12) return "harvest";
    return "grow";
  }

  let crops = {};
  let activeSeason = "all";
  let selectedMonth = 0; // 0 = show all 12 months

  function renderMonthStrip() {
    const host = document.getElementById("calMonthStrip");
    if (!host) return;
    host.textContent = "";
    const tr = PD.state.strings;
    const names = PD.state.lang === "ar" ? MONTHS_AR : MONTHS_EN;

    const allBtn = document.createElement("button");
    allBtn.type = "button";
    allBtn.className = "cal-month-btn" + (selectedMonth === 0 ? " is-selected" : "");
    allBtn.textContent = tr.cal_all_year || (PD.state.lang === "ar" ? "كل الشهور" : "Full year");
    allBtn.addEventListener("click", () => { selectedMonth = 0; render(); });
    host.appendChild(allBtn);

    names.forEach((label, idx) => {
      const m = idx + 1;
      const btn = document.createElement("button");
      btn.type = "button";
      btn.className = "cal-month-btn"
        + (m === CURRENT_MONTH ? " is-now" : "")
        + (selectedMonth === m ? " is-selected" : "");
      btn.textContent = label;
      btn.addEventListener("click", () => {
        selectedMonth = selectedMonth === m ? 0 : m;
        render();
      });
      host.appendChild(btn);
    });
  }

  function render() {
    renderMonthStrip();
    const tr = PD.state.strings;
    const lang = PD.state.lang || "ar";
    const names = lang === "ar" ? MONTHS_AR : MONTHS_EN;
    const q = String(document.getElementById("calSearch").value || "").trim().toLowerCase();

    const list = Object.entries(crops)
      .filter(([, v]) => activeSeason === "all" || v.season === activeSeason)
      .filter(([, v]) => selectedMonth === 0 || Boolean(monthStatus(v.season, selectedMonth)))
      .filter(([k, v]) => !q || String(v.ar || "").toLowerCase().includes(q) || String(v.en || "").toLowerCase().includes(q) || k.toLowerCase().includes(q));

    const host = document.getElementById("calGrid");
    const empty = document.getElementById("calEmpty");
    host.textContent = "";

    if (!list.length) {
      empty.textContent = tr.cal_empty || (lang === "ar" ? "مفيش محاصيل مطابقة للاختيار." : "No crops match this filter.");
      empty.classList.remove("hidden");
      return;
    }
    empty.classList.add("hidden");

    // Header row: Crop name + 12 months
    const headRow = document.createElement("div");
    headRow.className = "cal-row cal-header-row";
    const nameHead = document.createElement("div");
    nameHead.className = "cal-crop-col";
    nameHead.textContent = tr.cal_col_crop || (lang === "ar" ? "المحصول" : "Crop");
    headRow.appendChild(nameHead);
    names.forEach((mName, idx) => {
      const m = idx + 1;
      const cell = document.createElement("div");
      cell.className = "cal-cell cal-cell-head"
        + (m === CURRENT_MONTH ? " is-now" : "")
        + (selectedMonth === m ? " is-selected" : "");
      cell.textContent = mName;
      headRow.appendChild(cell);
    });
    host.appendChild(headRow);

    // One row per crop
    list.forEach(([key, v]) => {
      const row = document.createElement("div");
      row.className = "cal-row";

      const cropCol = document.createElement("a");
      cropCol.href = "/weather.html";
      cropCol.className = "cal-crop-col cal-crop-link";
      cropCol.addEventListener("click", () => {
        try { localStorage.setItem("pd_wx_crop", key); } catch (e) {}
      });
      const title = document.createElement("strong");
      title.textContent = lang === "ar" ? v.ar : v.en;
      const sub = document.createElement("span");
      sub.className = "muted";
      sub.textContent = tr["season_" + v.season] || v.season;
      cropCol.append(title, sub);
      row.appendChild(cropCol);

      for (let m = 1; m <= 12; m++) {
        const st = monthStatus(v.season, m);
        const cell = document.createElement("div");
        cell.className = "cal-cell"
          + (m === CURRENT_MONTH ? " is-now" : "")
          + (selectedMonth === m ? " is-selected" : "");
        if (st) {
          const bar = document.createElement("span");
          bar.className = "cal-bar is-" + st;
          bar.title = (lang === "ar" ? v.ar : v.en) + " — " + names[m - 1] + ": " + (tr["cal_leg_" + st] || st);
          cell.appendChild(bar);
        }
        row.appendChild(cell);
      }
      host.appendChild(row);
    });
  }

  PD.onReady(async () => {
    await PD.initCommon(render);
    try {
      const r = await fetch("/static/crops_meta.json");
      if (r.ok) crops = (await r.json()).crops || {};
    } catch (e) {}
    document.querySelectorAll("#calSeasonTabs .tab-btn").forEach((btn) => {
      btn.addEventListener("click", () => {
        activeSeason = btn.getAttribute("data-season") || "all";
        document.querySelectorAll("#calSeasonTabs .tab-btn").forEach((x) => x.classList.toggle("active", x === btn));
        render();
      });
    });
    document.getElementById("calSearch").addEventListener("input", render);
    render();
  });
})();
