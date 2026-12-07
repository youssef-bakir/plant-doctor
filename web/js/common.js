/* What it does: Shared i18n, theme/motion toggles, role-aware navigation, redirects, and micro-motion. */
window.PD = (function () {
  const state = {
    lang: localStorage.getItem("pd_lang") || "ar",
    theme: localStorage.getItem("pd_theme") || "light",
    reduceMotion: localStorage.getItem("pd_reduce_motion") === "1",
    strings: {},
    labelMap: {},
    user: null,
  };

  function applyThemeAndMotion() {
    document.documentElement.setAttribute("data-theme", state.theme);
    document.documentElement.setAttribute("data-reduce-motion", state.reduceMotion ? "true" : "false");
    document.documentElement.setAttribute("data-dev", new URLSearchParams(window.location.search).get("dev") === "1" ? "true" : "false");
  }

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
    const themeBtn = document.getElementById("themeToggle");
    if (themeBtn) {
      themeBtn.textContent = state.theme === "dark" ? (state.strings.theme_light || "Light") : (state.strings.theme_dark || "Dark");
    }
    const motBtn = document.getElementById("motionToggle");
    if (motBtn) {
      motBtn.textContent = state.reduceMotion ? (state.strings.motion_on || "Effects On") : (state.strings.motion_reduce || "Reduce Effects");
    }
  }

  function enforceRoleRedirect(user) {
    const path = window.location.pathname || "/";
    if (user && user.role === "engineer" && path !== "/expert.html" && path !== "/login.html" && path !== "/profile.html") {
      window.location.replace("/expert.html");
      return true;
    }
    if (user && user.role === "admin" && path !== "/admin.html" && path !== "/login.html" && path !== "/profile.html") {
      window.location.replace("/admin.html");
      return true;
    }
    if (user && user.role === "farmer" && (path === "/expert.html" || path === "/admin.html")) {
      window.location.replace("/");
      return true;
    }
    if (!user && (path === "/cases.html" || path === "/expert.html" || path === "/admin.html" || path === "/profile.html")) {
      window.location.replace("/login.html");
      return true;
    }
    return false;
  }

  function buildRoleNav() {
    const container = document.getElementById("navLinks");
    if (!container) return;
    container.textContent = "";
    const cur = window.location.pathname || "/";
    const u = state.user;
    let items = [];
    if (!u) {
      items = [
        { href: "/", key: "nav_home" },
        { href: "/diagnose.html", key: "nav_diagnose" },
        { href: "/soil.html", key: "nav_soil" },
        { href: "/login.html", key: "nav_login" },
      ];
    } else if (u.role === "farmer") {
      items = [
        { href: "/", key: "nav_home" },
        { href: "/diagnose.html", key: "nav_diagnose" },
        { href: "/soil.html", key: "nav_soil" },
        { href: "/cases.html", key: "nav_cases" },
      ];
    } else if (u.role === "engineer") {
      items = [{ href: "/expert.html", key: "nav_expert" }];
    } else if (u.role === "admin") {
      items = [{ href: "/admin.html", key: "nav_admin" }];
    }
    items.forEach((it) => {
      const a = document.createElement("a");
      a.href = it.href;
      a.textContent = state.strings[it.key] || it.key;
      if (cur === it.href) a.className = "active";
      container.appendChild(a);
    });
    if (u) {
      const acct = document.createElement("a");
      acct.href = "/profile.html";
      if (u.avatar_file) {
        const av = document.createElement("img");
        av.src = "/api/auth/avatar/" + encodeURIComponent(u.avatar_file);
        av.alt = u.username;
        av.style.inlineSize = "22px";
        av.style.blockSize = "22px";
        av.style.borderRadius = "50%";
        av.style.objectFit = "cover";
        acct.appendChild(av);
      }
      const sp = document.createElement("span");
      sp.textContent = u.username;
      acct.appendChild(sp);
      if (cur === "/profile.html") acct.className = "active";
      container.appendChild(acct);

      const out = document.createElement("button");
      out.type = "button";
      out.className = "nav-btn";
      out.textContent = state.strings.btn_logout || "Sign Out";
      out.addEventListener("click", async () => {
        await postJson("/api/auth/logout", {});
        window.location.href = "/login.html";
      });
      container.appendChild(out);
    }
  }

  function bindHeaderControls(onChange) {
    const burger = document.getElementById("navBurger");
    const drawer = document.getElementById("navDrawer");
    if (burger && drawer && !burger.dataset.bound) {
      burger.dataset.bound = "1";
      burger.addEventListener("click", () => drawer.classList.toggle("open"));
    }
    const langBtn = document.getElementById("langToggle");
    if (langBtn && !langBtn.dataset.bound) {
      langBtn.dataset.bound = "1";
      langBtn.addEventListener("click", async () => {
        state.lang = state.lang === "ar" ? "en" : "ar";
        localStorage.setItem("pd_lang", state.lang);
        const res = await fetch("/static/i18n/" + state.lang + ".json");
        state.strings = await res.json();
        applyStrings();
        buildRoleNav();
        if (onChange) onChange();
      });
    }
    const themeBtn = document.getElementById("themeToggle");
    if (themeBtn && !themeBtn.dataset.bound) {
      themeBtn.dataset.bound = "1";
      themeBtn.addEventListener("click", () => {
        state.theme = state.theme === "dark" ? "light" : "dark";
        localStorage.setItem("pd_theme", state.theme);
        applyThemeAndMotion();
        applyStrings();
      });
    }
    const motBtn = document.getElementById("motionToggle");
    if (motBtn && !motBtn.dataset.bound) {
      motBtn.dataset.bound = "1";
      motBtn.addEventListener("click", () => {
        state.reduceMotion = !state.reduceMotion;
        localStorage.setItem("pd_reduce_motion", state.reduceMotion ? "1" : "0");
        applyThemeAndMotion();
        applyStrings();
      });
    }
  }

  function initMotion() {
    const els = document.querySelectorAll(".reveal");
    if (!("IntersectionObserver" in window) || state.reduceMotion) {
      els.forEach((el) => el.classList.add("is-visible"));
    } else {
      const io = new IntersectionObserver((entries) => {
        entries.forEach((en) => {
          if (en.isIntersecting) {
            en.target.classList.add("is-visible");
            io.unobserve(en.target);
          }
        });
      }, { threshold: 0.12 });
      els.forEach((el) => io.observe(el));
    }
    document.querySelectorAll("[data-tilt]").forEach((card) => {
      if (state.reduceMotion) return;
      card.addEventListener("pointermove", (e) => {
        const r = card.getBoundingClientRect();
        const x = (e.clientX - r.left) / r.width - 0.5;
        const y = (e.clientY - r.top) / r.height - 0.5;
        card.style.transform = "perspective(700px) rotateX(" + (-y * 4).toFixed(2) + "deg) rotateY(" + (x * 4).toFixed(2) + "deg)";
      });
      card.addEventListener("pointerleave", () => {
        card.style.transform = "";
      });
    });
  }

  async function initCommon(onChange) {
    applyThemeAndMotion();
    const [trRes, lblRes, meRes] = await Promise.all([
      fetch("/static/i18n/" + state.lang + ".json"),
      fetch("/api/labels"),
      fetch("/api/auth/me"),
    ]);
    state.strings = await trRes.json();
    if (lblRes.ok) state.labelMap = (await lblRes.json()).labels || {};
    state.user = meRes.ok ? (await meRes.json()).user : null;
    applyStrings();
    if (enforceRoleRedirect(state.user)) return state;
    buildRoleNav();
    bindHeaderControls(onChange);
    initMotion();
    return state;
  }

  function displayLabel(code) {
    if (!code || code === "unknown") return state.strings.unknown_label || "Unknown";
    const entry = state.labelMap[code];
    if (entry && entry[state.lang]) return entry[state.lang];
    return code.replace("___", " — ").replace(/_/g, " ");
  }

  function translateError(code) {
    const key = "err_" + String(code || "network").toLowerCase();
    return state.strings[key] || String(code || "ERROR");
  }

  function postJson(url, body, method) {
    return fetch(url, {
      method: method || "POST",
      headers: { "Content-Type": "application/json", "X-Requested-With": "fetch" },
      body: body ? JSON.stringify(body) : undefined,
    });
  }

  function showToast(msg, kind) {
    let host = document.getElementById("toastHost");
    if (!host) {
      host = document.createElement("div");
      host.id = "toastHost";
      host.className = "toast-host";
      document.body.appendChild(host);
    }
    const t = document.createElement("div");
    t.className = "toast" + (kind === "warn" ? " warn" : "");
    t.textContent = msg;
    host.appendChild(t);
    setTimeout(() => t.remove(), 3500);
  }

  return { state, initCommon, displayLabel, translateError, postJson, showToast, applyStrings };
})();
