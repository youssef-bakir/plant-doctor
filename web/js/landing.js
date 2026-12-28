/* What it does: Populates Browse Plants with type/season filters from crops_meta.json and /api/labels. */
(function () {
  let cropsMeta = {};
  let typeFilter = "all";
  let seasonFilter = "all";

  function getCropCounts() {
    const counts = {};
    Object.keys(PD.state.labelMap).forEach((cls) => {
      if (cls === "unknown") return;
      const cropKey = cls.split("___")[0];
      const isHealthy = cls.endsWith("___healthy") || cls.endsWith("___healthy_plant");
      if (!counts[cropKey]) counts[cropKey] = { diseases: 0 };
      if (!isHealthy) counts[cropKey].diseases += 1;
    });
    return counts;
  }

  function renderLiveCounts(counts) {
    const cropCount = document.getElementById("cropCount");
    const diseaseCount = document.getElementById("diseaseCount");
    if (!cropCount || !diseaseCount) return;
    if (!Object.keys(PD.state.labelMap).length) {
      cropCount.textContent = "—";
      diseaseCount.textContent = "—";
      return;
    }
    const diseases = Object.values(counts).reduce((total, crop) => total + crop.diseases, 0);
    const formatter = new Intl.NumberFormat(PD.state.lang === "ar" ? "ar" : "en");
    cropCount.textContent = formatter.format(Object.keys(counts).length);
    diseaseCount.textContent = formatter.format(diseases);
  }

  function renderBrowsePlants() {
    const grid = document.getElementById("cropsShowcase");
    if (!grid) return;
    grid.textContent = "";
    const counts = getCropCounts();

    const unit = PD.state.strings.browse_diseases_unit || "diseases";
    const metaLookup = (key) => cropsMeta[String(key || "").toLowerCase()] || {};
    const crops = Object.keys(counts)
      .filter((k) => {
        const m = metaLookup(k);
        const type = m.type || "vegetables";
        const season = m.season || "year_round";
        return (typeFilter === "all" || type === typeFilter) && (seasonFilter === "all" || season === seasonFilter);
      })
      .sort((a, b) => (metaLookup(a)[PD.state.lang] || a).localeCompare(metaLookup(b)[PD.state.lang] || b, PD.state.lang));
    if (!crops.length) {
      const empty = document.createElement("p");
      empty.className = "empty-state muted";
      empty.textContent = PD.state.strings.crops_empty || "No plants match these filters.";
      grid.appendChild(empty);
    }
    crops.forEach((k) => {
        const lk = String(k).toLowerCase();
        const m = metaLookup(k);
        const card = document.createElement("a");
        card.href = "/weather.html";
        card.className = "crop-pill crop-card";
        card.addEventListener("click", () => {
          try { localStorage.setItem("pd_wx_crop", lk); } catch (e) {}
        });
        const nm = document.createElement("strong");
        nm.textContent = m[PD.state.lang] || k;
        const detail = document.createElement("span");
        detail.className = "crop-detail muted";
        const type = PD.state.strings["type_" + (m.type || "vegetables")] || "";
        const season = PD.state.strings["season_" + (m.season || "year_round")] || "";
        detail.textContent = type + (type && season ? " · " : "") + season;
        const cnt = document.createElement("span");
        cnt.className = "badge dev-only";
        cnt.textContent = counts[k].diseases + " " + unit;
        card.append(nm, detail);
        card.appendChild(cnt);
        grid.appendChild(card);
      });
  }

  function renderLanding() {
    renderLiveCounts(getCropCounts());
    renderBrowsePlants();
  }

  PD.onReady(async () => {
    const [, metaRes] = await Promise.all([
      PD.initCommon(renderLanding),
      fetch("/static/crops_meta.json"),
    ]);
    if (metaRes.ok) {
      cropsMeta = ((await metaRes.json()).crops) || {};
    }
    document.querySelectorAll("[data-filter-type]").forEach((btn) => {
      btn.addEventListener("click", () => {
        typeFilter = btn.getAttribute("data-filter-type");
        document.querySelectorAll("[data-filter-type]").forEach((b) => {
          const active = b === btn;
          b.classList.toggle("active", active);
          b.setAttribute("aria-pressed", active ? "true" : "false");
        });
        renderBrowsePlants();
      });
    });
    document.querySelectorAll("[data-filter-season]").forEach((btn) => {
      btn.addEventListener("click", () => {
        seasonFilter = btn.getAttribute("data-filter-season");
        document.querySelectorAll("[data-filter-season]").forEach((b) => {
          const active = b === btn;
          b.classList.toggle("active", active);
          b.setAttribute("aria-pressed", active ? "true" : "false");
        });
        renderBrowsePlants();
      });
    });
    renderLanding();
  });
})();
