/* What it does: Populates Browse Plants with type/season filters from crops_meta.json and /api/labels. */
(function () {
  let cropsMeta = {};
  let typeFilter = "all";
  let seasonFilter = "all";

  function renderBrowsePlants() {
    const grid = document.getElementById("cropsShowcase");
    if (!grid) return;
    grid.textContent = "";

    const counts = {};
    Object.keys(PD.state.labelMap).forEach((cls) => {
      if (cls === "unknown") return;
      const cropKey = cls.split("___")[0];
      const isHealthy = cls.endsWith("___healthy") || cls.endsWith("___healthy_plant");
      if (!counts[cropKey]) counts[cropKey] = { diseases: 0, total: 0 };
      counts[cropKey].total += 1;
      if (!isHealthy) counts[cropKey].diseases += 1;
    });

    const unit = PD.state.strings.browse_diseases_unit || "diseases";
    Object.keys(counts)
      .filter((k) => {
        const m = cropsMeta[k] || { type: "vegetables", season: "year_round" };
        return (typeFilter === "all" || m.type === typeFilter) && (seasonFilter === "all" || m.season === seasonFilter);
      })
      .sort((a, b) => counts[b].diseases - counts[a].diseases)
      .forEach((k) => {
        const m = cropsMeta[k] || {};
        const card = document.createElement("div");
        card.className = "crop-pill";
        const nm = document.createElement("strong");
        nm.textContent = (m[PD.state.lang]) || k;
        const cnt = document.createElement("span");
        cnt.className = "badge dev-only";
        cnt.textContent = counts[k].diseases + " " + unit;
        card.appendChild(nm);
        card.appendChild(cnt);
        grid.appendChild(card);
      });
  }

  document.addEventListener("DOMContentLoaded", async () => {
    const [, metaRes] = await Promise.all([
      PD.initCommon(renderBrowsePlants),
      fetch("/static/crops_meta.json"),
    ]);
    if (metaRes.ok) {
      cropsMeta = ((await metaRes.json()).crops) || {};
    }
    document.querySelectorAll("[data-filter-type]").forEach((btn) => {
      btn.addEventListener("click", () => {
        typeFilter = btn.getAttribute("data-filter-type");
        document.querySelectorAll("[data-filter-type]").forEach((b) => b.classList.toggle("active", b === btn));
        renderBrowsePlants();
      });
    });
    document.querySelectorAll("[data-filter-season]").forEach((btn) => {
      btn.addEventListener("click", () => {
        seasonFilter = btn.getAttribute("data-filter-season");
        document.querySelectorAll("[data-filter-season]").forEach((b) => b.classList.toggle("active", b === btn));
        renderBrowsePlants();
      });
    });
    renderBrowsePlants();
  });
})();
