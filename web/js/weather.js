/* What it does: Dedicated weather, spraying windows, irrigation timing, and 5-day forecast page. */
(function () {
  let lastCoords = null;
  let lastData = null;
  let cropCatalog = [];

  function fillCropSelect(sel, selected) {
    if (!sel) return;
    sel.textContent = "";
    const lang = (window.PD && PD.state && PD.state.lang) || "ar";
    cropCatalog.forEach((c) => {
      const opt = document.createElement("option");
      opt.value = c.key;
      opt.textContent = c[lang] || c.en || c.key;
      sel.appendChild(opt);
    });
    if (selected && cropCatalog.some((c) => c.key === selected)) sel.value = selected;
  }

  function makeMetric(lbl, val) {
    const box = document.createElement("div");
    box.className = "weather-metric";
    const s = document.createElement("span");
    s.className = "muted";
    s.textContent = lbl;
    const st = document.createElement("strong");
    const bdi = document.createElement("bdi");
    bdi.dir = "ltr";
    bdi.textContent = val;
    st.appendChild(bdi);
    box.append(s, st);
    return box;
  }

  function renderWindows(host, hours, emptyKey) {
    host.textContent = "";
    if (!hours || !hours.length) {
      const p = document.createElement("p");
      p.className = "muted";
      p.style.margin = "0";
      p.textContent = PD.state.strings[emptyKey] || "No ideal window in the next 24h";
      host.appendChild(p);
      return;
    }
    hours.forEach((hh) => {
      const chip = document.createElement("span");
      chip.className = "badge badge-accent wx-window-chip";
      chip.textContent = hh;
      host.appendChild(chip);
    });
  }

  function renderWeather(d) {
    lastData = d;
    const tr = PD.state.strings;
    document.getElementById("wxLoading").classList.add("hidden");
    document.getElementById("wxError").classList.add("hidden");
    document.getElementById("wxContent").classList.remove("hidden");

    const govKey = d.detected_gov || d.gov || "cairo";
    const govSel = document.getElementById("wxGov");
    if (govSel && d.location_source === "gps" && govKey) {
      govSel.value = govKey;
      try { localStorage.setItem("pd_gov", govKey); } catch (e) {}
    }

    const locBar = document.getElementById("wxLocationBar");
    if (locBar) {
      const govName = tr["gov_" + govKey] || govKey;
      const locText = document.getElementById("wxLocText");
      locText.textContent = d.location_source === "gps"
        ? ((tr.weather_detected_gps || "GPS location") + ": " + govName)
        : ((tr.weather_selected_gov || "Selected governorate") + ": " + govName);
      const coordsEl = document.getElementById("wxCoordsPill");
      coordsEl.textContent = "";
      const cbdi = document.createElement("bdi");
      cbdi.dir = "ltr";
      cbdi.textContent = d.lat + ", " + d.lon;
      coordsEl.appendChild(cbdi);
      const sunEl = document.getElementById("wxSunPill");
      if (d.sunrise && d.sunset) {
        sunEl.textContent = "";
        const sbdi = document.createElement("bdi");
        sbdi.dir = "ltr";
        sbdi.textContent = "☀ " + d.sunrise + " — " + d.sunset;
        sunEl.appendChild(sbdi);
        sunEl.classList.remove("hidden");
      } else {
        sunEl.classList.add("hidden");
      }
      document.getElementById("wxUpdatedText").textContent = d.updated_at
        ? ((tr.weather_updated_at || "Updated") + ": " + d.updated_at)
        : "";
      locBar.classList.remove("hidden");
    }

    const score = Math.max(0, Math.min(100, Number(d.spray_score ?? 80)));
    const scoreBadge = document.getElementById("wxScoreBadge");
    const scoreFill = document.getElementById("wxScoreFill");
    if (scoreBadge && scoreFill) {
      scoreBadge.textContent = (tr.weather_spray_score || "Spray readiness") + ": " + score + "/100";
      scoreFill.style.inlineSize = score + "%";
      scoreFill.className = "wx-score-fill " + (score >= 75 ? "is-good" : (score >= 45 ? "is-mid" : "is-bad"));
    }

    const cur = document.getElementById("wxCurrentMetrics");
    cur.textContent = "";
    cur.append(
      makeMetric(tr.weather_temp || "Temp", d.temperature_c + " °C"),
      makeMetric(tr.weather_feels || "Feels like", (d.feels_like_c ?? d.temperature_c) + " °C"),
      makeMetric(tr.weather_humidity || "Humidity", d.humidity_pct + "%"),
      makeMetric(tr.weather_wind || "Wind", d.wind_kmh + " km/h"),
      makeMetric(tr.weather_rain || "Rain", d.rain_mm + " mm")
    );

    const spray = document.getElementById("wxSprayAlert");
    spray.className = "alert " + (d.spray_level === "warn" ? "alert-accent" : "alert-ok");
    spray.textContent = "";
    const sMain = document.createElement("strong");
    sMain.textContent = tr[d.spray_code] || d.spray_code;
    const sIrr = document.createElement("div");
    sIrr.className = "muted";
    sIrr.style.marginBlockStart = "0.25rem";
    sIrr.textContent = tr[d.irrigation_code] || d.irrigation_code;
    spray.append(sMain, sIrr);

    renderWindows(document.getElementById("wxBestSpray"), d.best_spray_windows, "weather_no_spray_window");
    renderWindows(document.getElementById("wxBestIrr"), d.best_irrigate_windows, "weather_no_irr_window");

    const tipsEl = document.getElementById("wxTipsList");
    tipsEl.textContent = "";
    (d.tips || []).forEach((code) => {
      const li = document.createElement("li");
      li.textContent = tr[code] || code;
      tipsEl.appendChild(li);
    });

    const rulesEl = document.getElementById("wxRulesList");
    if (rulesEl && d.rules_used) {
      const r = d.rules_used;
      rulesEl.textContent = "";
      const waterLbl = tr["water_need_" + (r.water_need || "medium")] || r.water_need;
      const rows = [
        (tr.rule_crop_temp || "Ideal crop temp") + ": " + r.crop_temp_min + "° – " + r.crop_temp_max + "°C",
        (tr.rule_spray_temp || "Safe spray temp") + ": " + r.spray_temp_min + "° – " + r.spray_temp_max + "°C",
        (tr.rule_spray_wind || "Max wind for spraying") + ": < " + r.spray_wind_max + " km/h",
        (tr.rule_rain_avoid || "Rain threshold") + ": < " + r.rain_avoid_mm + " mm / " + r.rain_prob_avoid_pct + "%",
        (tr.rule_fungal_hum || "Fungal humidity alert") + ": ≥ " + r.hum_fungal_risk + "%",
        (tr.rule_water_need || "Water need") + ": " + waterLbl,
      ];
      rows.forEach((txt) => {
        const li = document.createElement("li");
        li.textContent = txt;
        rulesEl.appendChild(li);
      });
    }

    const hEl = document.getElementById("wxHourlyGrid");
    hEl.textContent = "";
    (d.hourly_next || []).forEach((h) => {
      const card = document.createElement("div");
      card.className = "wx-hour-card" + (h.spray_good ? " is-good" : "");
      const t = document.createElement("strong");
      t.textContent = h.time;
      const tmp = document.createElement("div");
      tmp.textContent = h.temp + "°";
      const meta = document.createElement("div");
      meta.className = "muted";
      meta.style.fontSize = "0.75rem";
      meta.textContent = (tr.weather_wind || "W") + ": " + h.wind;
      const rp = document.createElement("div");
      rp.className = "muted";
      rp.style.fontSize = "0.75rem";
      rp.textContent = (tr.weather_rain_prob || "Rain") + ": " + h.rain_prob + "%";
      card.append(t, tmp, meta, rp);
      hEl.appendChild(card);
    });

    const dEl = document.getElementById("wxDailyList");
    dEl.textContent = "";
    (d.daily || []).forEach((day) => {
      const row = document.createElement("div");
      row.className = "wx-daily-row";
      const dateEl = document.createElement("strong");
      dateEl.textContent = day.date;
      const temps = document.createElement("bdi");
      temps.dir = "ltr";
      temps.textContent = day.t_min + "° / " + day.t_max + "°";
      const wind = document.createElement("span");
      wind.className = "muted";
      const wl = document.createElement("span"); wl.textContent = (tr.weather_wind || "Wind") + ": ";
      const wb = document.createElement("bdi"); wb.dir = "ltr"; wb.textContent = day.wind_max + " km/h";
      wind.append(wl, wb);
      const rain = document.createElement("span");
      rain.className = "badge" + (day.rain_prob >= 50 ? " badge-accent" : "");
      const rl = document.createElement("span"); rl.textContent = (tr.weather_rain_prob || "Rain") + ": ";
      const rb = document.createElement("bdi"); rb.dir = "ltr"; rb.textContent = day.rain_prob + "% (" + day.rain_mm + " mm)";
      rain.append(rl, rb);
      row.append(dateEl, temps, wind, rain);
      dEl.appendChild(row);
    });
  }

  async function fetchWeather() {
    const gov = document.getElementById("wxGov").value || "cairo";
    const crop = document.getElementById("wxCrop").value || "general";
    const soil = document.getElementById("wxSoil").value || "loamy";
    try {
      localStorage.setItem("pd_gov", gov);
      localStorage.setItem("pd_wx_crop", crop);
      localStorage.setItem("pd_wx_soil", soil);
    } catch (e) {}

    document.getElementById("wxLoading").classList.remove("hidden");
    document.getElementById("wxError").classList.add("hidden");

    const params = new URLSearchParams({ crop: crop, soil: soil });
    if (lastCoords) {
      params.set("lat", String(lastCoords.lat));
      params.set("lon", String(lastCoords.lon));
    } else {
      params.set("gov", gov);
    }
    try {
      const resp = await fetch("/api/weather?" + params.toString());
      if (!resp.ok) throw new Error("unavailable");
      renderWeather(await resp.json());
    } catch (e) {
      document.getElementById("wxLoading").classList.add("hidden");
      document.getElementById("wxContent").classList.add("hidden");
      document.getElementById("wxError").classList.remove("hidden");
    }
  }

  PD.onReady(async () => {
    await PD.initCommon(() => {
      const govSel = document.getElementById("wxGov");
      const cropSel = document.getElementById("wxCrop");
      if (govSel && window.PDWeather) PDWeather.fillGovSelect(govSel, govSel.value || "cairo");
      if (cropSel && cropCatalog.length) fillCropSelect(cropSel, cropSel.value || "general");
      if (lastData) renderWeather(lastData);
    });

    const govSel = document.getElementById("wxGov");
    const cropSel = document.getElementById("wxCrop");
    const savedGov = localStorage.getItem("pd_gov") || (PD.state.user && PD.state.user.governorate) || "cairo";
    if (window.PDWeather) PDWeather.fillGovSelect(govSel, savedGov);
    const savedCrop = localStorage.getItem("pd_wx_crop") || "general";
    const savedSoil = localStorage.getItem("pd_wx_soil");
    if (savedSoil) document.getElementById("wxSoil").value = savedSoil;

    try {
      const cr = await fetch("/api/weather/crops");
      if (cr.ok) cropCatalog = (await cr.json()).crops || [];
    } catch (e) {}
    fillCropSelect(cropSel, savedCrop);

    govSel.addEventListener("change", () => { lastCoords = null; fetchWeather(); });
    document.getElementById("wxCrop").addEventListener("change", fetchWeather);
    document.getElementById("wxSoil").addEventListener("change", fetchWeather);
    const refreshBtn = document.getElementById("wxRefreshBtn");
    if (refreshBtn) refreshBtn.addEventListener("click", fetchWeather);
    if (PD.bindListenButton) {
      PD.bindListenButton("wxListenBtn", () => {
        const lang = PD.state.lang;
        const govSel = document.getElementById("wxGov");
        const gov = govSel && govSel.selectedOptions[0] ? govSel.selectedOptions[0].textContent.trim() : "";
        const score = (document.getElementById("wxScoreBadge") || {}).textContent?.trim() || "";
        const spray = (document.getElementById("wxSprayAlert") || {}).textContent?.trim() || "";
        const tips = Array.from(document.querySelectorAll("#wxTipsList li, #wxTipsList p, #wxTipsList div"))
          .slice(0, 2).map((el) => el.textContent.trim()).filter(Boolean);
        if (lang === "ar") {
          const lines = ["أهلاً بيك. ده ملخص الطقس والرش النهاردة" + (gov ? " في " + gov : "") + "."];
          if (score) lines.push("مؤشر جاهزية الرش حالياً: " + score + ".");
          if (spray) lines.push(spray + ".");
          if (tips.length) lines.push("وأهم نصيحة ليك دلوقتي: " + tips.join("، و "));
          return lines.join(" ");
        }
        const lines = ["Here is today's weather and spraying briefing" + (gov ? " for " + gov : "") + "."];
        if (score) lines.push("Spray readiness score: " + score + ".");
        if (spray) lines.push(spray + ".");
        if (tips.length) lines.push("Key advice: " + tips.join(". "));
        return lines.join(" ");
      });
    }
    document.getElementById("wxGpsBtn").addEventListener("click", () => {
      if (!navigator.geolocation) {
        PD.showToast(PD.state.strings.weather_gps_denied || "GPS unavailable", "warn");
        return;
      }
      const btn = document.getElementById("wxGpsBtn");
      btn.disabled = true;
      btn.textContent = PD.state.strings.weather_locating || "...";
      navigator.geolocation.getCurrentPosition(
        (pos) => {
          btn.disabled = false;
          btn.textContent = PD.state.strings.weather_use_gps || "My GPS";
          lastCoords = { lat: pos.coords.latitude, lon: pos.coords.longitude };
          PD.showToast(PD.state.strings.weather_gps_ok || "Location detected!");
          fetchWeather();
        },
        () => {
          btn.disabled = false;
          btn.textContent = PD.state.strings.weather_use_gps || "My GPS";
          PD.showToast(PD.state.strings.weather_gps_denied || "GPS denied", "warn");
        },
        { timeout: 8000 }
      );
    });

    fetchWeather();
  });
})();
