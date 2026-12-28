/* What it does: Clean tabbed guide for official outlets, certified seeds, and fertilizers with verified links & phones. */
(function () {
  let allItems = [];
  let activeCat = "all";

  function fillFilterGov(sel) {
    sel.textContent = "";
    const allOpt = document.createElement("option");
    allOpt.value = "";
    allOpt.textContent = PD.state.strings.filter_all || "All";
    sel.appendChild(allOpt);
    if (window.PDWeather) {
      PDWeather.GOVS.forEach((g) => {
        const opt = document.createElement("option");
        opt.value = g;
        opt.textContent = PDWeather.govLabel(g);
        sel.appendChild(opt);
      });
    }
  }

  function updateTabs() {
    const tr = PD.state.strings;
    const counts = {
      all: allItems.length,
      outlet: allItems.filter((x) => x.category === "outlet").length,
      seed: allItems.filter((x) => x.category === "seed").length,
      fertilizer: allItems.filter((x) => x.category === "fertilizer").length,
    };
    const labels = {
      all: tr.filter_all || "All",
      outlet: tr.sp_cat_outlet || "Approved outlets",
      seed: tr.sp_cat_seed || "Seeds",
      fertilizer: tr.sp_cat_fertilizer || "Fertilizers",
    };
    document.querySelectorAll("#suppliesTabBar .tab-btn").forEach((btn) => {
      const c = btn.getAttribute("data-cat");
      btn.textContent = (labels[c] || c) + " (" + (counts[c] || 0) + ")";
      btn.classList.toggle("active", c === activeCat);
    });
    const secTitle = document.getElementById("suppliesSectionTitle");
    if (secTitle) secTitle.textContent = labels[activeCat] || labels.all;
  }

  function extractPhonesAndUrl(text) {
    const src = String(text || "");
    const phones = Array.from(new Set(src.match(/\b(?:0\d{9,10}|19\d{3})\b/g) || []));
    const urls = src.match(/https?:\/\/[^\s)]+/g) || [];
    return { phones, url: urls[0] || "" };
  }

  function renderSupplies() {
    updateTabs();
    const tr = PD.state.strings;
    const host = document.getElementById("suppliesList");
    const empty = document.getElementById("suppliesEmpty");
    const q = String((document.getElementById("spSearch") || {}).value || "").trim().toLowerCase();
    const gov = String((document.getElementById("spFilterGov") || {}).value || "");

    const visible = allItems
      .filter((it) => activeCat === "all" || it.category === activeCat)
      .filter((it) => !gov || !it.governorate || it.governorate === gov)
      .filter((it) => {
        if (!q) return true;
        return [it.name, it.crop_hint, it.outlet_location, it.notes, it.price_info]
          .some((f) => String(f || "").toLowerCase().includes(q));
      });

    const cb = document.getElementById("suppliesCountBadge");
    if (cb) cb.textContent = (tr.supplies_count_lbl || "Listed entries") + ": " + visible.length;
    host.textContent = "";
    empty.classList.toggle("hidden", visible.length > 0);

    visible.forEach((it) => {
      const card = document.createElement("article");
      card.className = "request-card accent-" + (it.category || "seed");
      const head = document.createElement("div");
      head.className = "request-card-head";
      const title = document.createElement("strong");
      title.textContent = it.name;
      const badge = document.createElement("span");
      badge.className = "badge " + (it.availability === "available" ? "badge-accent" : "");
      badge.textContent = tr["sp_avail_" + it.availability] || it.availability;
      head.append(title, badge);

      const badges = document.createElement("div");
      badges.className = "badge-list";
      const catB = document.createElement("span");
      catB.className = "chip";
      catB.textContent = tr["sp_cat_" + it.category] || it.category;
      badges.appendChild(catB);
      if (it.governorate) {
        const gb = document.createElement("span");
        gb.className = "chip";
        gb.textContent = tr["gov_" + it.governorate] || it.governorate;
        badges.appendChild(gb);
      }
      card.append(head, badges);

      const kv = document.createElement("div");
      kv.className = "card-kv-list";
      const addKv = (k, v) => {
        if (!v) return;
        const row = document.createElement("div");
        row.className = "card-kv-row";
        const ke = document.createElement("span"); ke.className = "card-kv-key"; ke.textContent = k;
        const ve = document.createElement("span"); ve.className = "card-kv-val"; ve.textContent = v;
        row.append(ke, ve);
        kv.appendChild(row);
      };
      addKv(tr.sp_lbl_scope || "Scope / crop", it.crop_hint);
      addKv(tr.lbl_outlet || "Outlet / location", it.outlet_location);
      addKv(tr.lbl_price_ref || "Price / contact", it.price_info);
      if (kv.children.length) card.appendChild(kv);

      const combined = String(it.price_info || "") + " " + String(it.notes || "");
      const { phones, url } = extractPhonesAndUrl(combined);
      const cleanNotes = String(it.notes || "").replace(/الموقع الرسمي:\s*https?:\/\/[^\s)]+/g, "").trim();
      if (cleanNotes) {
        const n = document.createElement("div");
        n.className = "muted";
        n.style.fontSize = "0.89rem";
        n.textContent = cleanNotes;
        card.appendChild(n);
      }

      if (phones.length || url) {
        const actions = document.createElement("div");
        actions.className = "card-actions-bar";
        phones.slice(0, 2).forEach((ph) => {
          const call = document.createElement("a");
          call.href = "tel:" + ph;
          call.className = "btn btn-secondary";
          const lbl = document.createElement("span"); lbl.textContent = (tr.btn_call || "Call") + ": ";
          const num = document.createElement("bdi"); num.dir = "ltr"; num.textContent = ph;
          call.append(lbl, num);
          actions.appendChild(call);
        });
        if (url && /^https?:\/\//i.test(url)) {
          const site = document.createElement("a");
          site.href = url;
          site.target = "_blank";
          site.rel = "noopener noreferrer";
          site.className = "btn btn-primary";
          site.textContent = tr.btn_official_site || "Official website";
          actions.appendChild(site);
        }
        card.appendChild(actions);
      }
      host.appendChild(card);
    });
  }

  async function loadSupplies() {
    const resp = await fetch("/api/supplies");
    if (resp.ok) {
      allItems = (await resp.json()).items || [];
      renderSupplies();
    }
  }

  PD.onReady(async () => {
    await PD.initCommon(() => {
      fillFilterGov(document.getElementById("spFilterGov"));
      renderSupplies();
    });
    fillFilterGov(document.getElementById("spFilterGov"));
    document.querySelectorAll("#suppliesTabBar .tab-btn").forEach((btn) => {
      btn.addEventListener("click", () => {
        activeCat = btn.getAttribute("data-cat") || "outlet";
        renderSupplies();
      });
    });
    document.getElementById("spFilterGov").addEventListener("change", renderSupplies);
    const spSearch = document.getElementById("spSearch");
    if (spSearch) spSearch.addEventListener("input", renderSupplies);
    await loadSupplies();
  });
})();
