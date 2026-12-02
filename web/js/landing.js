/* What it does: Populates real crop counts from /api/labels and launches landing 3D + count-up motion. */
(function () {
  function runCountUps() {
    document.querySelectorAll("[data-countup]").forEach((el) => {
      const target = parseFloat(el.getAttribute("data-countup"));
      const suffix = el.getAttribute("data-suffix") || "";
      if (PD.state.reduceMotion) {
        el.textContent = target + suffix;
        return;
      }
      const start = performance.now();
      const dur = 750;
      const step = (now) => {
        const p = Math.min(1, (now - start) / dur);
        const val = target % 1 === 0 ? Math.round(target * p) : (target * p).toFixed(1);
        el.textContent = val + suffix;
        if (p < 1) requestAnimationFrame(step);
      };
      requestAnimationFrame(step);
    });
  }

  function renderSupportedCrops() {
    const grid = document.getElementById("cropsShowcase");
    const totalEl = document.getElementById("totalClassesBadge");
    if (!grid) return;
    grid.textContent = "";
    const labels = Object.keys(PD.state.labelMap).filter((k) => k !== "unknown");
    if (totalEl) totalEl.textContent = labels.length + " " + (PD.state.strings.landing_classes_unit || "classes");

    const cropMap = {};
    labels.forEach((cls) => {
      const cropKey = cls.split("___")[0];
      const disp = PD.displayLabel(cls).split("—")[0].split("-")[0].trim();
      if (!cropMap[cropKey]) cropMap[cropKey] = { name: disp, count: 0 };
      cropMap[cropKey].count += 1;
    });

    Object.keys(cropMap).sort((a, b) => cropMap[b].count - cropMap[a].count).forEach((k) => {
      const card = document.createElement("div");
      card.className = "crop-pill";
      const nm = document.createElement("strong");
      nm.textContent = cropMap[k].name || k;
      const cnt = document.createElement("span");
      cnt.className = "badge";
      cnt.textContent = String(cropMap[k].count);
      card.appendChild(nm);
      card.appendChild(cnt);
      grid.appendChild(card);
    });
  }

  document.addEventListener("DOMContentLoaded", async () => {
    await PD.initCommon(renderSupportedCrops);
    Hero3D.mount("heroCanvasStage", "heroFallbackSvg");
    renderSupportedCrops();
    runCountUps();
  });
})();
