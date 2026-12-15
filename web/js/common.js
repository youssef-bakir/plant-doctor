/* What it does: Shared i18n, theme toggle, role-aware navigation, and micro-motion. */
window.PD = (function () {
  const state = {
    lang: localStorage.getItem("pd_lang") || "ar",
    theme: localStorage.getItem("pd_theme") || "light",
    strings: {},
    labelMap: {},
    user: null,
  };

  function applyThemeAndMotion() {
    document.documentElement.setAttribute("data-theme", state.theme);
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
    document.querySelectorAll("[data-i18n-aria-label]").forEach((el) => {
      const k = el.getAttribute("data-i18n-aria-label");
      if (state.strings[k]) el.setAttribute("aria-label", state.strings[k]);
    });
    document.querySelectorAll("[data-i18n-alt]").forEach((el) => {
      const k = el.getAttribute("data-i18n-alt");
      if (state.strings[k]) el.setAttribute("alt", state.strings[k]);
    });
    updateControlLabels();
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
    const actions = document.getElementById("navActions");
    if (!container || !actions) return;
    container.textContent = "";
    actions.textContent = "";
    const cur = window.location.pathname || "/";
    const u = state.user;
    let items = [];
    if (!u) {
      items = [
        { href: "/", key: "nav_home" },
        { href: "/diagnose.html", key: "nav_diagnose" },
        { href: "/soil.html", key: "nav_soil" },
      ];
    } else if (u.role === "farmer") {
      items = [
        { href: "/", key: "nav_home" },
        { href: "/diagnose.html", key: "nav_diagnose" },
        { href: "/soil.html", key: "nav_soil" },
        { href: "/cases.html", key: "nav_cases" },
      ];
    } else if (u.role === "engineer") {
      items = [{ href: "/expert.html", key: "nav_consultations" }];
    } else if (u.role === "admin") {
      items = [{ href: "/admin.html", key: "nav_admin" }];
    }
    items.forEach((it) => {
      const a = document.createElement("a");
      a.href = it.href;
      a.textContent = state.strings[it.key] || it.key;
      const active = cur === it.href.split("#")[0] && (!it.href.includes("#") || window.location.hash === it.href.slice(it.href.indexOf("#")));
      if (active) {
        a.className = "active";
        a.setAttribute("aria-current", "page");
      }
      a.addEventListener("click", closeMobileNav);
      container.appendChild(a);
    });
    if (u) {
      const account = document.createElement("details");
      account.className = "account-menu";
      const summary = document.createElement("summary");
      summary.className = "account-toggle";
      summary.setAttribute("aria-label", state.strings.nav_account || "Account");
      if (u.avatar_file) {
        const av = document.createElement("img");
        av.src = "/api/auth/avatar/" + encodeURIComponent(u.avatar_file);
        av.alt = u.username;
        av.className = "account-avatar";
        summary.appendChild(av);
      } else {
        const initial = document.createElement("span");
        initial.className = "account-avatar account-initial";
        initial.textContent = Array.from(u.username || "?")[0].toLocaleUpperCase();
        initial.setAttribute("aria-hidden", "true");
        summary.appendChild(initial);
      }
      const chevron = makeSvg("svg", { viewBox: "0 0 20 20", "aria-hidden": "true" });
      chevron.appendChild(makeSvg("path", { d: "m5 7 5 5 5-5" }));
      summary.appendChild(chevron);
      account.appendChild(summary);
      const menu = document.createElement("div");
      menu.className = "account-dropdown";
      const profile = document.createElement("a");
      profile.href = "/profile.html";
      profile.textContent = state.strings.nav_profile || "Profile";
      if (cur === "/profile.html") profile.setAttribute("aria-current", "page");
      menu.appendChild(profile);
      menu.appendChild(makeMenuControl("nav_language", makeLanguageButton()));
      menu.appendChild(makeMenuControl("nav_theme", makeThemeButton()));
      const out = document.createElement("button");
      out.type = "button";
      out.className = "account-action logout-action";
      out.textContent = state.strings.btn_logout || "Sign out";
      out.addEventListener("click", async () => {
        await postJson("/api/auth/logout", {});
        window.location.href = "/login.html";
      });
      menu.appendChild(out);
      account.appendChild(menu);
      actions.appendChild(account);
    } else {
      actions.appendChild(makeLanguageButton());
      actions.appendChild(makeThemeButton());
      actions.appendChild(makeActionLink("/login.html", "nav_login", "btn-secondary"));
      actions.appendChild(makeActionLink("/register.html", "nav_register", "btn-primary"));
    }
    updateControlLabels();
  }

  function makeLanguageButton() {
    const button = document.createElement("button");
    button.type = "button";
    button.id = "langToggle";
    button.className = "icon-action lang-action";
    const key = state.lang === "ar" ? "lang_short_en" : "lang_short_ar";
    button.textContent = state.strings[key] || (state.lang === "ar" ? "EN" : "AR");
    return button;
  }

  function makeThemeButton() {
    const button = document.createElement("button");
    button.type = "button";
    button.id = "themeToggle";
    button.className = "icon-action theme-action";
    const icon = makeSvg("svg", { viewBox: "0 0 24 24", "aria-hidden": "true" });
    if (state.theme === "dark") {
      icon.appendChild(makeSvg("circle", { cx: "12", cy: "12", r: "4" }));
      icon.appendChild(makeSvg("path", { d: "M12 2v2m0 16v2M4.93 4.93l1.42 1.42m11.3 11.3 1.42 1.42M2 12h2m16 0h2M4.93 19.07l1.42-1.42m11.3-11.3 1.42-1.42" }));
    } else {
      icon.appendChild(makeSvg("path", { d: "M20.5 15.5A8.5 8.5 0 0 1 8.5 3.5 8.5 8.5 0 1 0 20.5 15.5z" }));
    }
    button.appendChild(icon);
    return button;
  }

  function makeSvg(tagName, attributes) {
    const node = document.createElementNS("http://www.w3.org/2000/svg", tagName);
    Object.keys(attributes).forEach((key) => node.setAttribute(key, attributes[key]));
    return node;
  }

  function makeActionLink(href, key, style) {
    const link = document.createElement("a");
    link.href = href;
    link.className = "btn " + style;
    link.textContent = state.strings[key] || key;
    link.addEventListener("click", closeMobileNav);
    return link;
  }

  function makeMenuControl(labelKey, control) {
    const row = document.createElement("div");
    row.className = "account-setting-row";
    const label = document.createElement("span");
    label.textContent = state.strings[labelKey] || labelKey;
    row.append(label, control);
    return row;
  }

  function updateControlLabels() {
    const langBtn = document.getElementById("langToggle");
    if (langBtn) {
      langBtn.setAttribute("aria-label", state.strings.lang_switch || "Switch language");
      langBtn.title = state.strings.lang_switch || "Switch language";
    }
    const themeBtn = document.getElementById("themeToggle");
    if (themeBtn) {
      const label = state.theme === "dark" ? state.strings.theme_light : state.strings.theme_dark;
      themeBtn.setAttribute("aria-label", label || "Change theme");
      themeBtn.title = label || "Change theme";
    }
    const burger = document.getElementById("navBurger");
    if (burger) {
      const opened = burger.getAttribute("aria-expanded") === "true";
      const key = opened ? "menu_close" : "menu_open";
      burger.setAttribute("aria-label", state.strings[key] || "Menu");
      burger.title = state.strings[key] || "Menu";
      const icon = burger.querySelector("svg");
      if (icon) {
        icon.textContent = "";
        const line = opened ? "m6 6 12 12M18 6 6 18" : "M4 7h16M4 12h16M4 17h16";
        icon.appendChild(makeSvg("path", { d: line }));
      }
    }
    const links = document.getElementById("navLinks");
    if (links) links.setAttribute("aria-label", state.strings.nav_main || "Main navigation");
    const brand = document.getElementById("brandHome");
    if (brand) brand.setAttribute("aria-label", state.strings.app_title || "Plant Doctor");
  }

  function closeMobileNav() {
    const burger = document.getElementById("navBurger");
    const drawer = document.getElementById("navDrawer");
    if (!burger || !drawer) return;
    burger.setAttribute("aria-expanded", "false");
    drawer.classList.remove("open");
    updateControlLabels();
  }

  function bindHeaderControls(onChange) {
    const burger = document.getElementById("navBurger");
    const drawer = document.getElementById("navDrawer");
    if (burger && drawer && !burger.dataset.bound) {
      burger.dataset.bound = "1";
      burger.addEventListener("click", () => {
        const open = burger.getAttribute("aria-expanded") !== "true";
        burger.setAttribute("aria-expanded", open ? "true" : "false");
        drawer.classList.toggle("open", open);
        updateControlLabels();
      });
      document.addEventListener("keydown", (event) => {
        if (event.key === "Escape") {
          closeMobileNav();
          document.querySelector(".account-menu[open]")?.removeAttribute("open");
        }
      });
    }
    const langBtn = document.getElementById("langToggle");
    if (langBtn && !langBtn.dataset.bound) {
      langBtn.dataset.bound = "1";
      langBtn.addEventListener("click", async () => {
        state.lang = state.lang === "ar" ? "en" : "ar";
        localStorage.setItem("pd_lang", state.lang);
        const res = await fetch("/static/i18n/" + state.lang + ".json?v=17", { cache: "no-store" });
        state.strings = await res.json();
        applyStrings();
        buildRoleNav();
        bindHeaderControls(onChange);
        closeMobileNav();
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
        buildRoleNav();
        bindHeaderControls(onChange);
      });
    }
  }

  function initMotion() {
    const els = document.querySelectorAll(".reveal");
    const prefersLessMotion = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    if (!("IntersectionObserver" in window) || prefersLessMotion) {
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
      if (prefersLessMotion) return;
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
      fetch("/static/i18n/" + state.lang + ".json?v=17", { cache: "no-store" }),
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

  let lightboxState = null;
  function openLightbox(src, caption) {
    if (!src) return;
    if (!lightboxState) {
      const overlay = document.createElement("div");
      overlay.id = "pdLightbox";
      overlay.className = "pd-lightbox hidden";
      overlay.setAttribute("role", "dialog");
      overlay.setAttribute("aria-modal", "true");

      const bar = document.createElement("div");
      bar.className = "pd-lightbox-bar";
      const capEl = document.createElement("div");
      capEl.className = "pd-lightbox-caption";
      const btns = document.createElement("div");
      btns.className = "pd-lightbox-actions";
      const zoomBtn = document.createElement("button");
      zoomBtn.type = "button";
      zoomBtn.className = "pd-lightbox-btn";
      const closeBtn = document.createElement("button");
      closeBtn.type = "button";
      closeBtn.className = "pd-lightbox-btn";
      closeBtn.textContent = "×";
      closeBtn.setAttribute("aria-label", state.strings.cam_close || "Close");
      btns.appendChild(zoomBtn);
      btns.appendChild(closeBtn);
      bar.appendChild(capEl);
      bar.appendChild(btns);

      const stage = document.createElement("div");
      stage.className = "pd-lightbox-stage";
      const img = document.createElement("img");
      img.className = "pd-lightbox-img";
      stage.appendChild(img);

      overlay.appendChild(bar);
      overlay.appendChild(stage);
      document.body.appendChild(overlay);

      const setZoom = (zoomed) => {
        lightboxState.zoomed = zoomed;
        img.classList.toggle("is-zoomed", zoomed);
        stage.classList.toggle("is-zoomed", zoomed);
        zoomBtn.textContent = zoomed ? (state.strings.lightbox_zoom_out || "1x") : (state.strings.lightbox_zoom_in || "2x");
      };
      const close = () => {
        overlay.classList.add("hidden");
        setZoom(false);
      };

      zoomBtn.addEventListener("click", (e) => { e.stopPropagation(); setZoom(!lightboxState.zoomed); });
      img.addEventListener("click", (e) => { e.stopPropagation(); setZoom(!lightboxState.zoomed); });
      closeBtn.addEventListener("click", close);
      overlay.addEventListener("click", (e) => { if (e.target === overlay || e.target === stage) close(); });
      document.addEventListener("keydown", (e) => {
        if (e.key === "Escape" && !overlay.classList.contains("hidden")) close();
      });
      lightboxState = { overlay, capEl, img, setZoom };
    }
    lightboxState.img.src = src;
    lightboxState.img.alt = caption || "";
    lightboxState.capEl.textContent = caption || "";
    lightboxState.setZoom(false);
    lightboxState.overlay.classList.remove("hidden");
  }

  return { state, initCommon, displayLabel, translateError, postJson, showToast, applyStrings, openLightbox };
})();
