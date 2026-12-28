/* What it does: Direct farmer-to-buyer crop marketplace with dynamic crops and governorate filters. */
(function () {
  let listings = [];
  let crops = [];

  function cropLabel(key) {
    const c = crops.find((x) => x.key === key);
    if (!c) return key;
    return c[PD.state.lang] || c.en || key;
  }

  function fillFilterSelect(sel, items) {
    sel.textContent = "";
    const allOpt = document.createElement("option");
    allOpt.value = "";
    allOpt.textContent = PD.state.strings.filter_all || "All";
    sel.appendChild(allOpt);
    items.forEach((it) => {
      const opt = document.createElement("option");
      opt.value = it.value;
      opt.textContent = it.label;
      sel.appendChild(opt);
    });
  }

  function populateSelects() {
    const govItems = window.PDWeather ? PDWeather.GOVS.map((g) => ({ value: g, label: PDWeather.govLabel(g) })) : [];
    const cropItems = crops.filter((c) => c.key !== "general").map((c) => ({ value: c.key, label: c[PD.state.lang] || c.en }));
    fillFilterSelect(document.getElementById("mkFilterGov"), govItems);
    fillFilterSelect(document.getElementById("mkFilterCrop"), cropItems);
    const mkGov = document.getElementById("mkGov");
    if (window.PDWeather) PDWeather.fillGovSelect(mkGov, mkGov.value || (PD.state.user && PD.state.user.governorate) || "cairo");
    const mkCrop = document.getElementById("mkCrop");
    const prev = mkCrop.value;
    mkCrop.textContent = "";
    cropItems.forEach((c) => {
      const opt = document.createElement("option");
      opt.value = c.value;
      opt.textContent = c.label;
      mkCrop.appendChild(opt);
    });
    if (prev) mkCrop.value = prev;
  }

  function renderListings() {
    const tr = PD.state.strings;
    const host = document.getElementById("marketList");
    const empty = document.getElementById("marketEmpty");
    const q = String((document.getElementById("mkSearch") || {}).value || "").trim().toLowerCase();
    const visible = listings.filter((m) => !q || cropLabel(m.crop).toLowerCase().includes(q) || String(m.notes || "").toLowerCase().includes(q) || String(m.quantity_text || "").toLowerCase().includes(q));
    const availCount = visible.filter((m) => m.status === "available").length;
    const cb = document.getElementById("marketCountBadge");
    if (cb) cb.textContent = (tr.market_avail_count || "Available offers") + ": " + availCount;
    host.textContent = "";
    empty.classList.toggle("hidden", visible.length > 0);
    const u = PD.state.user;
    visible.forEach((m) => {
      const card = document.createElement("article");
      card.className = "request-card " + (m.status === "available" ? "accent-open" : "accent-closed");
      const head = document.createElement("div");
      head.className = "request-card-head";
      const title = document.createElement("strong");
      title.textContent = cropLabel(m.crop) + (m.quantity_text ? " — " + m.quantity_text : "");
      const badge = document.createElement("span");
      badge.className = "badge " + (m.status === "available" ? "badge-accent" : "");
      badge.textContent = tr["market_status_" + m.status] || m.status;
      head.append(title, badge);
      const badges = document.createElement("div");
      badges.className = "badge-list";
      if (m.governorate) {
        const g = document.createElement("span");
        g.className = "chip";
        g.textContent = tr["gov_" + m.governorate] || m.governorate;
        badges.appendChild(g);
      }
      if (m.price_text) {
        const p = document.createElement("span");
        p.className = "chip";
        p.textContent = m.price_text;
        badges.appendChild(p);
      }
      const contact = document.createElement("div");
      contact.className = "card-kv-list";
      if (m.price_text) {
        const rp = document.createElement("div"); rp.className = "card-kv-row";
        const kp = document.createElement("span"); kp.className = "card-kv-key"; kp.textContent = tr.lbl_price || "Price";
        const vp = document.createElement("span"); vp.className = "card-kv-val"; vp.textContent = m.price_text;
        rp.append(kp, vp); contact.appendChild(rp);
      }
      const rs = document.createElement("div"); rs.className = "card-kv-row";
      const ks = document.createElement("span"); ks.className = "card-kv-key"; ks.textContent = tr.lbl_seller || "Farmer";
      const vs = document.createElement("span"); vs.className = "card-kv-val"; vs.textContent = (m.full_name || m.username || "") + " · " + String(m.created_at || "").slice(0, 10);
      rs.append(ks, vs); contact.appendChild(rs);
      card.append(head, badges, contact);
      if (m.notes) {
        const n = document.createElement("div");
        n.textContent = m.notes;
        card.appendChild(n);
      }
      if (m.contact_phone) card.appendChild(PD.makeContactBar(m.contact_phone));
      if (u && (u.role === "admin" || u.id === m.user_id)) {
        const actions = document.createElement("div");
        actions.className = "card-actions-bar";
        const togBtn = document.createElement("button");
        togBtn.type = "button";
        togBtn.className = "btn btn-secondary";
        const nextSt = m.status === "available" ? "sold" : "available";
        togBtn.textContent = nextSt === "sold" ? (tr.market_mark_sold || "Mark sold") : (tr.market_mark_avail || "Mark available");
        togBtn.addEventListener("click", async () => {
          await PD.postJson("/api/market/" + m.id + "/status", { status: nextSt });
          loadListings();
        });
        const delBtn = document.createElement("button");
        delBtn.type = "button";
        delBtn.className = "btn btn-warn";
        delBtn.textContent = tr.btn_delete || "Delete";
        delBtn.addEventListener("click", async () => {
          if (!window.confirm(tr.confirm_delete_item || "Delete this item?")) return;
          await PD.postJson("/api/market/" + m.id, null, "DELETE");
          loadListings();
        });
        actions.append(togBtn, delBtn);
        card.appendChild(actions);
      }
      host.appendChild(card);
    });
  }

  async function loadListings() {
    const p = new URLSearchParams();
    const g = document.getElementById("mkFilterGov").value || "";
    const c = document.getElementById("mkFilterCrop").value || "";
    if (g) p.set("gov", g);
    if (c) p.set("crop", c);
    const resp = await fetch("/api/market?" + p.toString());
    if (resp.ok) {
      listings = (await resp.json()).listings || [];
      renderListings();
    }
  }

  PD.onReady(async () => {
    await PD.initCommon(() => { populateSelects(); renderListings(); });
    try {
      const cr = await fetch("/api/weather/crops");
      if (cr.ok) crops = (await cr.json()).crops || [];
    } catch (e) {}
    populateSelects();
    await loadListings();

    document.getElementById("mkFilterGov").addEventListener("change", loadListings);
    document.getElementById("mkFilterCrop").addEventListener("change", loadListings);
    const mkSearch = document.getElementById("mkSearch");
    if (mkSearch) mkSearch.addEventListener("input", renderListings);
    document.getElementById("toggleMarketFormBtn").addEventListener("click", () => {
      if (!PD.state.user) {
        window.location.href = "/login.html?next=/market.html";
        return;
      }
      const pEl = document.getElementById("mkPhone");
      if (pEl && !pEl.value && PD.state.user.phone) pEl.value = PD.state.user.phone;
      document.getElementById("marketFormCard").classList.toggle("hidden");
    });
    document.getElementById("mkSaveBtn").addEventListener("click", async () => {
      const tr = PD.state.strings;
      const err = document.getElementById("mkErr");
      const ok = PD.validateFields([
        { id: "mkCrop", label: tr.weather_crop_label || "Crop" },
        { id: "mkPhone", label: tr.contact_phone_required || "Phone", test: (v) => v.replace(/[^\d]/g, "").length >= 7 },
      ], err);
      if (!ok) return;
      const resp = await PD.postJson("/api/market", {
        crop: document.getElementById("mkCrop").value,
        governorate: document.getElementById("mkGov").value,
        quantity_text: document.getElementById("mkQty").value,
        price_text: document.getElementById("mkPrice").value,
        contact_phone: document.getElementById("mkPhone").value,
        notes: document.getElementById("mkNotes").value,
      });
      if (!resp.ok) {
        err.textContent = PD.translateError((await resp.json().catch(() => ({}))).error_code);
        err.classList.remove("hidden");
        return;
      }
      document.getElementById("marketFormCard").reset();
      document.getElementById("marketFormCard").classList.add("hidden");
      PD.showToast(PD.state.strings.market_posted || "Published");
      await loadListings();
    });
  });
})();
