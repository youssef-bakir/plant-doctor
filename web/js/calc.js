/* What it does: Egyptian land area converter (feddan/qirat/sahm/m²) & simple dose calculator. */
(function () {
  const FEDDAN_SQM = 4200.83;
  const QIRAT_PER_FEDDAN = 24;
  const SAHM_PER_FEDDAN = 576;
  let syncing = false;

  function fmt(n) {
    return Number.isFinite(n) ? (Math.round(n * 100) / 100).toString() : "0";
  }

  function updateFromFeddan(fed) {
    if (syncing) return;
    syncing = true;
    const f = Math.max(0, Number(fed) || 0);
    document.getElementById("cFeddan").value = fmt(f);
    document.getElementById("cQirat").value = fmt(f * QIRAT_PER_FEDDAN);
    document.getElementById("cSahm").value = fmt(f * SAHM_PER_FEDDAN);
    document.getElementById("cSqm").value = fmt(f * FEDDAN_SQM);
    syncing = false;
  }

  function renderDose() {
    const tr = PD.state.strings;
    const fed = Math.max(0, Number(document.getElementById("dFeddan").value) || 0);
    const rate = Math.max(0, Number(document.getElementById("dRate").value) || 0);
    const tank = Math.max(1, Number(document.getElementById("dTank").value) || 20);
    const totalDose = fed * rate;
    const waterLiters = fed * 200; // Common ~200L/feddan spray volume heuristic
    const tanks = waterLiters / tank;
    const dosePerTank = tanks > 0 ? totalDose / tanks : 0;

    const host = document.getElementById("calcDoseResult");
    host.textContent = "";
    const add = (k, v) => {
      const row = document.createElement("div");
      row.className = "card-kv-row";
      const ke = document.createElement("span"); ke.className = "card-kv-key"; ke.textContent = k;
      const ve = document.createElement("strong"); ve.className = "card-kv-val"; ve.textContent = v;
      row.append(ke, ve);
      host.appendChild(row);
    };
    add(tr.calc_total_qty || "Total required amount", fmt(totalDose));
    add(tr.calc_est_water || "Estimated spray water (200 L/feddan)", fmt(waterLiters) + " L");
    add(tr.calc_tanks_needed || "Number of tanks", fmt(tanks));
    add(tr.calc_per_tank || "Amount per tank", fmt(dosePerTank));
  }

  PD.onReady(async () => {
    await PD.initCommon(renderDose);
    document.getElementById("cFeddan").addEventListener("input", (e) => {
      const f = Number(e.target.value) || 0;
      if (syncing) return;
      syncing = true;
      document.getElementById("cQirat").value = fmt(f * QIRAT_PER_FEDDAN);
      document.getElementById("cSahm").value = fmt(f * SAHM_PER_FEDDAN);
      document.getElementById("cSqm").value = fmt(f * FEDDAN_SQM);
      syncing = false;
    });
    document.getElementById("cQirat").addEventListener("input", (e) => updateFromFeddan((Number(e.target.value) || 0) / QIRAT_PER_FEDDAN));
    document.getElementById("cSahm").addEventListener("input", (e) => updateFromFeddan((Number(e.target.value) || 0) / SAHM_PER_FEDDAN));
    document.getElementById("cSqm").addEventListener("input", (e) => updateFromFeddan((Number(e.target.value) || 0) / FEDDAN_SQM));

    ["dFeddan", "dRate", "dTank"].forEach((id) => {
      document.getElementById(id).addEventListener("input", renderDose);
    });
    renderDose();
  });
})();
