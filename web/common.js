/* What it does: Shared AR/EN i18n, auth session helper, and label formatter using textContent only. */
window.PD = (function () {
  const state = {
    lang: localStorage.getItem("pd_lang") || "ar",
    strings: {},
    labelMap: {},
    user: null,
  };

  function applyStrings() {
    document.documentElement.lang = state.lang;
    document.documentElement.dir = state.lang === "ar" ? "rtl" : "ltr";
    document.querySelectorAll("[data-i18n]").forEach((el) => {
      const k = el.getAttribute("data-i18n");
      if (state.strings[k]) {
        el.textContent = state.strings[k];
      }
    });
    document.querySelectorAll("[data-i18n-placeholder]").forEach((el) => {
      const k = el.getAttribute("data-i18n-placeholder");
      if (state.strings[k]) {
        el.setAttribute("placeholder", state.strings[k]);
      }
    });
  }

  async function initCommon(onLanguageChange) {
    const [trRes, lblRes, meRes] = await Promise.all([
      fetch("/static/" + state.lang + ".json"),
      fetch("/api/labels"),
      fetch("/api/auth/me"),
    ]);
    state.strings = await trRes.json();
    if (lblRes.ok) {
      const data = await lblRes.json();
      state.labelMap = data.labels || {};
    }
    state.user = meRes.ok ? (await meRes.json()).user : null;
    applyStrings();

    const toggle = document.getElementById("langToggle");
    if (toggle && !toggle.dataset.bound) {
      toggle.dataset.bound = "1";
      toggle.addEventListener("click", async () => {
        state.lang = state.lang === "ar" ? "en" : "ar";
        localStorage.setItem("pd_lang", state.lang);
        const res = await fetch("/static/" + state.lang + ".json");
        state.strings = await res.json();
        applyStrings();
        if (onLanguageChange) {
          onLanguageChange();
        }
      });
    }
    return state;
  }

  function displayLabel(code) {
    if (!code || code === "unknown") {
      return state.strings.unknown_label || "unknown";
    }
    const entry = state.labelMap[code];
    if (entry && entry[state.lang]) {
      return entry[state.lang];
    }
    return code.replace("___", " — ").replace(/_/g, " ");
  }

  function translateError(code) {
    const key = "err_" + String(code || "network").toLowerCase();
    return state.strings[key] || String(code || "ERROR");
  }

  function postJson(url, body, method) {
    return fetch(url, {
      method: method || "POST",
      headers: {
        "Content-Type": "application/json",
        "X-Requested-With": "fetch",
      },
      body: body ? JSON.stringify(body) : undefined,
    });
  }

  return { state, initCommon, displayLabel, translateError, postJson };
})();
