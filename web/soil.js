/* What it does: Submits soil NPK/climate inputs and renders top-3 crops with range checks. */
(function () {
  let lastSoilResult = null;

  function renderSoil(res) {
    lastSoilResult = res;
    document.getElementById("soilResultCard").classList.remove("hidden");
    const wrap = document.getElementById("soilTop3Wrap");
    wrap.textContent = "";
    (res.top3 || []).forEach((item, idx) => {
      const card = document.createElement("div");
      card.className = "case-item";
      const h3 = document.createElement("strong");
      h3.textContent = "#" + (idx + 1) + " " + item.crop + " (" + Math.round(item.probability * 100) + "%)";
      card.appendChild(h3);
      const chips = document.createElement("div");
      chips.className = "chips";
      (item.checks || []).forEach((chk) => {
        const sp = document.createElement("span");
        sp.className = "chip";
        const stTxt = chk.status === "inside" ? PD.state.strings.soil_range_inside : PD.state.strings.soil_range_outside;
        sp.textContent = chk.feature + "=" + chk.value + " [" + chk.p05 + "–" + chk.p95 + "] (" + stTxt + ")";
        chips.appendChild(sp);
      });
      card.appendChild(chips);
      wrap.appendChild(card);
    });
  }

  document.addEventListener("DOMContentLoaded", async () => {
    await PD.initCommon(() => {
      if (lastSoilResult) renderSoil(lastSoilResult);
    });
    document.getElementById("soilBtn").addEventListener("click", async () => {
      const err = document.getElementById("soilErr");
      err.classList.add("hidden");
      const payload = {
        N: parseFloat(document.getElementById("soilN").value),
        P: parseFloat(document.getElementById("soilP").value),
        K: parseFloat(document.getElementById("soilK").value),
        temperature: parseFloat(document.getElementById("soilTemp").value),
        humidity: parseFloat(document.getElementById("soilHum").value),
        ph: parseFloat(document.getElementById("soilPh").value),
        rainfall: parseFloat(document.getElementById("soilWater").value),
      };
      const resp = await PD.postJson("/api/soil/recommend", payload);
      const data = await resp.json();
      if (!resp.ok) {
        err.textContent = PD.translateError(data.error_code);
        err.classList.remove("hidden");
        return;
      }
      renderSoil(data);
    });
  });
})();
