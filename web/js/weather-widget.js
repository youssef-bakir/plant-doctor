/* What it does: Reusable live weather & spraying advice widget (Open-Meteo via /api/weather). */
window.PDWeather = (function () {
  const GOVS = [
    "cairo", "giza", "alexandria", "dakahlia", "sharqia", "gharbia", "menoufia",
    "qalyubia", "beheira", "kafr_el_sheikh", "damietta", "ismailia", "suez",
    "port_said", "fayoum", "beni_suef", "minya", "assiut", "sohag", "qena",
    "luxor", "aswan", "red_sea", "new_valley", "matrouh", "north_sinai", "south_sinai",
  ];

  function govLabel(key) {
    const s = (window.PD && PD.state && PD.state.strings) || {};
    return s["gov_" + key] || key.replace(/_/g, " ");
  }

  function fillGovSelect(sel, selected) {
    if (!sel) return;
    sel.textContent = "";
    GOVS.forEach((g) => {
      const opt = document.createElement("option");
      opt.value = g;
      opt.textContent = govLabel(g);
      sel.appendChild(opt);
    });
    if (selected && GOVS.includes(selected)) sel.value = selected;
  }

  function makeMetric(labelText, valText) {
    const box = document.createElement("div");
    box.className = "weather-metric";
    const lbl = document.createElement("span");
    lbl.className = "muted";
    lbl.textContent = labelText;
    const val = document.createElement("strong");
    val.textContent = valText;
    box.append(lbl, val);
    return box;
  }

  function mountOne(host) {
    const st = (window.PD && PD.state) || { strings: {}, user: null };
    const tr = st.strings || {};
    host.textContent = "";
    host.className = "card weather-card no-print";

    const head = document.createElement("div");
    head.className = "weather-head";
    const title = document.createElement("strong");
    title.textContent = tr.weather_title || "Weather & Spraying Advice";
    const controls = document.createElement("div");
    controls.className = "weather-controls";

    const sel = document.createElement("select");
    sel.className = "weather-select";
    sel.setAttribute("aria-label", tr.profile_governorate || "Governorate");
    const savedGov = localStorage.getItem("pd_gov") || (st.user && st.user.governorate) || "cairo";
    fillGovSelect(sel, savedGov);

    const gpsBtn = document.createElement("button");
    gpsBtn.type = "button";
    gpsBtn.className = "btn btn-secondary";
    gpsBtn.textContent = tr.weather_use_gps || "My GPS";

    const moreLink = document.createElement("a");
    moreLink.href = "/weather.html";
    moreLink.className = "btn btn-secondary";
    moreLink.textContent = tr.weather_more_details || "Full forecast";

    controls.append(sel, gpsBtn, moreLink);
    head.append(title, controls);

    const body = document.createElement("div");
    body.className = "weather-body";
    const status = document.createElement("p");
    status.className = "muted";
    status.style.margin = "0";
    status.textContent = tr.weather_loading || "Loading...";
    body.appendChild(status);

    host.append(head, body);

    async function load(url) {
      body.textContent = "";
      const loading = document.createElement("p");
      loading.className = "muted";
      loading.style.margin = "0";
      loading.textContent = tr.weather_loading || "Loading...";
      body.appendChild(loading);
      try {
        const resp = await fetch(url);
        if (!resp.ok) throw new Error("unavailable");
        const d = await resp.json();
        if (d.location_source === "gps" && d.detected_gov) {
          sel.value = d.detected_gov;
          try { localStorage.setItem("pd_gov", d.detected_gov); } catch (e) {}
          PD.showToast((tr.weather_detected_gps || "GPS location") + ": " + govLabel(d.detected_gov));
        }
        body.textContent = "";
        const metrics = document.createElement("div");
        metrics.className = "weather-metrics";
        metrics.append(
          makeMetric(tr.weather_temp || "Temp", d.temperature_c + " °C"),
          makeMetric(tr.weather_humidity || "Humidity", d.humidity_pct + "%"),
          makeMetric(tr.weather_wind || "Wind", d.wind_kmh + " km/h"),
          makeMetric(tr.weather_rain || "Rain", d.rain_mm + " mm")
        );
        const advice = document.createElement("div");
        advice.className = "alert " + (d.spray_level === "warn" ? "alert-accent" : "alert-ok");
        advice.style.margin = "0";
        const sprayTxt = document.createElement("strong");
        sprayTxt.textContent = tr[d.spray_code] || d.spray_code;
        const irrTxt = document.createElement("div");
        irrTxt.className = "muted";
        irrTxt.style.marginBlockStart = "0.2rem";
        irrTxt.textContent = tr[d.irrigation_code] || d.irrigation_code;
        advice.append(sprayTxt, irrTxt);
        body.append(metrics, advice);
      } catch (e) {
        body.textContent = "";
        const err = document.createElement("p");
        err.className = "muted";
        err.style.margin = "0";
        err.textContent = tr.weather_unavailable || "Weather service unavailable right now.";
        body.appendChild(err);
      }
    }

    sel.addEventListener("change", () => {
      try { localStorage.setItem("pd_gov", sel.value); } catch (e) {}
      load("/api/weather?gov=" + encodeURIComponent(sel.value));
    });

    gpsBtn.addEventListener("click", () => {
      if (!navigator.geolocation) {
        PD.showToast(tr.weather_gps_denied || "GPS unavailable", "warn");
        return;
      }
      gpsBtn.disabled = true;
      navigator.geolocation.getCurrentPosition(
        (pos) => {
          gpsBtn.disabled = false;
          load("/api/weather?lat=" + encodeURIComponent(pos.coords.latitude) + "&lon=" + encodeURIComponent(pos.coords.longitude));
        },
        () => {
          gpsBtn.disabled = false;
          PD.showToast(tr.weather_gps_denied || "GPS permission denied", "warn");
        },
        { timeout: 8000 }
      );
    });

    load("/api/weather?gov=" + encodeURIComponent(sel.value || "cairo"));
  }

  function mountAll() {
    document.querySelectorAll("[data-weather-widget]").forEach(mountOne);
  }

  return { GOVS, govLabel, fillGovSelect, mountAll };
})();
