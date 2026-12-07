/* What it does: Soil advisor sliders, presets, localized crop cards, match bars, and range explanation chips. */
(function () {
  let cropNames = {};
  let lastResult = null;

  const FEAT_LABELS = { N: "soil_feature_n", P: "soil_feature_p", K: "soil_feature_k", temperature: "soil_feature_temp", humidity: "soil_feature_humidity", ph: "soil_feature_ph", rainfall: "soil_feature_water" };

  function localizedCrop(code) {
    const entry = cropNames[code];
    return (entry && entry[PD.state.lang]) || code;
  }

  function makeSproutSvg() {
    const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
    svg.setAttribute("width", "24");
    svg.setAttribute("height", "24");
    svg.setAttribute("viewBox", "0 0 24 24");
    svg.setAttribute("fill", "none");
    svg.setAttribute("stroke", "currentColor");
    svg.setAttribute("stroke-width", "2");
    const p = document.createElementNS("http://www.w3.org/2000/svg", "path");
    p.setAttribute("d", "M12 21V9M12 13c4-1 7-4 8-8-4 1-7 4-8 8zM12 15c-4-1-6-3-7-7 3 1 6 3 7 7z");
    svg.appendChild(p);
    return svg;
  }

  function bindSliderPair(rangeId, numId) {
    const r = document.getElementById(rangeId);
    const n = document.getElementById(numId);
    r.addEventListener("input", () => { n.value = r.value; });
    n.addEventListener("input", () => { r.value = n.value; });
  }

  function applyPreset(vals) {
    const pairs = [["rangeN", "soilN", vals[0]], ["rangeP", "soilP", vals[1]], ["rangeK", "soilK", vals[2]],
      ["rangeTemp", "soilTemp", vals[3]], ["rangeHum", "soilHum", vals[4]], ["rangePh", "soilPh", vals[5]], ["rangeWater", "soilWater", vals[6]]];
    pairs.forEach(([ri, ni, v]) => {
      document.getElementById(ri).value = String(v);
      document.getElementById(ni).value = String(v);
    });
  }

  function renderSoil(res) {
    lastResult = res;
    document.getElementById("soilResultCard").classList.remove("hidden");
    const wrap = document.getElementById("soilTop3Wrap");
    wrap.textContent = "";
    const fl = FEAT_LABELS;
    (res.top3 || []).forEach((item, idx) => {
      const card = document.createElement("article");
      card.className = "card card-interactive";

      const head = document.createElement("div");
      head.style.display = "flex";
      head.style.alignItems = "center";
      head.style.gap = "0.5rem";
      head.appendChild(makeSproutSvg());
      const h3 = document.createElement("h3");
      h3.style.margin = "0";
      const pct = Math.round(item.probability * 100);
      const isDev = new URLSearchParams(window.location.search).get("dev") === "1";
      h3.textContent = localizedCrop(item.crop) + (isDev ? " (" + pct + "%)" : "");
      head.appendChild(h3);
      card.appendChild(head);

      const track = document.createElement("div");
      track.className = "bar-track";
      if (!isDev) track.classList.add("dev-only");
      track.style.marginBlock = "0.6rem";
      const fill = document.createElement("div");
      fill.className = "bar-fill";
      fill.style.inlineSize = Math.max(pct, 6) + "%";
      track.appendChild(fill);
      card.appendChild(track);

      const chips = document.createElement("div");
      chips.className = "chips";
      (item.checks || []).forEach((chk) => {
        const sp = document.createElement("span");
        sp.className = chk.status === "inside" ? "chip" : "badge badge-warn";
        const stTxt = chk.status === "inside" ? PD.state.strings.soil_range_inside : PD.state.strings.soil_range_outside;
        sp.textContent = (PD.state.strings[fl[chk.feature]] || chk.feature) + ": " + chk.value + " (" + stTxt + ")";
        chips.appendChild(sp);
      });
      card.appendChild(chips);
      wrap.appendChild(card);
    });
  }

  document.addEventListener("DOMContentLoaded", async () => {
    const [, cropsRes] = await Promise.all([
      PD.initCommon(() => { if (lastResult) renderSoil(lastResult); }),
      fetch("/static/soil_crops.json"),
    ]);
    if (cropsRes.ok) cropNames = await cropsRes.json();

    [["rangeN", "soilN"], ["rangeP", "soilP"], ["rangeK", "soilK"], ["rangeTemp", "soilTemp"],
      ["rangeHum", "soilHum"], ["rangePh", "soilPh"], ["rangeWater", "soilWater"]].forEach(([r, n]) => bindSliderPair(r, n));

    document.getElementById("presetNile").addEventListener("click", () => applyPreset([105, 45, 45, 25, 72, 7.1, 140]));
    document.getElementById("presetSandy").addEventListener("click", () => applyPreset([45, 30, 35, 29, 55, 7.6, 80]));

    document.getElementById("soilBtn").addEventListener("click", async () => {
      const err = document.getElementById("soilErr");
      const button = document.getElementById("soilBtn");
      const loading = document.getElementById("soilLoading");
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
      if (Object.values(payload).some((v) => Number.isNaN(v))) {
        err.textContent = PD.state.strings.err_network;
        err.classList.remove("hidden");
        return;
      }
      button.disabled = true;
      button.setAttribute("aria-busy", "true");
      loading.classList.remove("hidden");
      try {
        const resp = await PD.postJson("/api/soil/recommend", payload);
        const data = await resp.json();
        if (!resp.ok) {
          err.textContent = PD.translateError(data.error_code);
          err.classList.remove("hidden");
          return;
        }
        renderSoil(data);
      } catch (error) {
        err.textContent = PD.state.strings.err_network;
        err.classList.remove("hidden");
      } finally {
        button.disabled = false;
        button.removeAttribute("aria-busy");
        loading.classList.add("hidden");
      }
    });
  });
})();
