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

  function enhancePasswordInputs() {
    document.querySelectorAll('input[type="password"]').forEach((inp) => {
      if (inp.dataset.pwEnhanced) return;
      inp.dataset.pwEnhanced = "1";
      const wrap = document.createElement("div");
      wrap.className = "pw-field-wrap";
      inp.parentNode.insertBefore(wrap, inp);
      wrap.appendChild(inp);
      const btn = document.createElement("button");
      btn.type = "button";
      btn.className = "pw-toggle-btn";
      btn.setAttribute("aria-label", state.strings.pw_show || "Show password");
      const draw = (shown) => {
        btn.textContent = "";
        const svg = makeSvg("svg", { viewBox: "0 0 24 24", "aria-hidden": "true" });
        if (shown) {
          svg.appendChild(makeSvg("path", { d: "M17.94 17.94A10.94 10.94 0 0 1 12 20c-7 0-11-8-11-8a21.8 21.8 0 0 1 5.06-5.94M9.9 4.24A9.12 9.12 0 0 1 12 4c7 0 11 8 11 8a21.8 21.8 0 0 1-3.17 4.49M1 1l22 22" }));
        } else {
          svg.appendChild(makeSvg("path", { d: "M1 12s4-8 11-8 11 8 11 8-4 8-11 8-11-8-11-8z" }));
          svg.appendChild(makeSvg("circle", { cx: "12", cy: "12", r: "3" }));
        }
        btn.appendChild(svg);
      };
      draw(false);
      btn.addEventListener("click", () => {
        const show = inp.type === "password";
        inp.type = show ? "text" : "password";
        btn.setAttribute("aria-label", show ? (state.strings.pw_hide || "Hide password") : (state.strings.pw_show || "Show password"));
        draw(show);
      });
      wrap.appendChild(btn);
    });
  }

  let activeLangCallback = null;

  function buildBreadcrumb(force) {
    const path = window.location.pathname || "/";
    if (path === "/" || path === "/index.html") return;
    const container = document.querySelector("main.page-main > .container");
    if (!container) return;
    const existing = container.querySelector(".pd-breadcrumb");
    if (existing) {
      if (!force) return;
      existing.remove();
    }
    const tr = state.strings;
    const map = {
      "/diagnose.html": [{ key: "nav_diagnose" }],
      "/soil.html": [{ key: "nav_soil" }],
      "/weather.html": [{ key: "nav_weather" }],
      "/cases.html": [{ key: "nav_cases" }],
      "/expert.html": [{ key: "nav_consultations" }],
      "/admin.html": [{ key: "nav_admin" }],
      "/profile.html": [{ key: "nav_profile" }],
      "/login.html": [{ key: "nav_login" }],
      "/register.html": [{ key: "nav_register" }],
      "/hub.html": [{ key: "nav_hub" }],
      "/jobs.html": [{ href: "/hub.html", key: "nav_hub" }, { key: "jobs_title" }],
      "/market.html": [{ href: "/hub.html", key: "nav_hub" }, { key: "market_title" }],
      "/supplies.html": [{ href: "/hub.html", key: "nav_hub" }, { key: "supplies_title" }],
      "/support.html": [{ href: "/hub.html", key: "nav_hub" }, { key: "support_title" }],
      "/calendar.html": [{ href: "/hub.html", key: "nav_hub" }, { key: "cal_title" }],
      "/calc.html": [{ href: "/hub.html", key: "nav_hub" }, { key: "calc_title" }],
      "/contact.html": [{ key: "footer_contact_link" }],
    };
    const trail = map[path];
    if (!trail) return;
    const nav = document.createElement("nav");
    nav.className = "pd-breadcrumb no-print";
    nav.setAttribute("aria-label", "Breadcrumb");
    const home = document.createElement("a");
    home.href = "/";
    home.textContent = tr.bc_home || "Home";
    nav.appendChild(home);
    trail.forEach((step) => {
      const sep = document.createElement("span");
      sep.className = "bc-sep";
      sep.setAttribute("aria-hidden", "true");
      sep.textContent = "/";
      nav.appendChild(sep);
      if (step.href) {
        const a = document.createElement("a");
        a.href = step.href;
        a.textContent = tr[step.key] || step.key;
        nav.appendChild(a);
      } else {
        const cur = document.createElement("span");
        cur.className = "bc-current";
        cur.textContent = tr[step.key] || step.key;
        nav.appendChild(cur);
      }
    });
    container.insertBefore(nav, container.firstChild);
  }

  function buildUnifiedFooter(force) {
    const footer = document.querySelector("footer.site-footer");
    if (!footer) return;
    const inner = footer.querySelector(".footer-inner");
    if (!inner) return;
    if (inner.classList.contains("footer-single-bar") && !force) return;
    const tr = state.strings;
    inner.classList.remove("home-footer-grid", "footer-minimal", "footer-single-bar");
    inner.classList.add("footer-single-bar");
    inner.textContent = "";

    const devText = document.createElement("span");
    devText.textContent = tr.footer_dev_by || "Developed by Youssef Bakir";

    const links = document.createElement("div");
    links.className = "footer-single-links";
    const emailLink = document.createElement("a");
    emailLink.href = "mailto:youssebakir19@gmail.com";
    emailLink.className = "footer-email-link";
    const bdi = document.createElement("bdi");
    bdi.setAttribute("dir", "ltr");
    bdi.textContent = "youssebakir19@gmail.com";
    emailLink.appendChild(bdi);

    const contactLink = document.createElement("a");
    contactLink.href = "/contact.html";
    contactLink.textContent = tr.footer_contact_link || "Contact us";

    links.append(emailLink, contactLink);
    inner.append(devText, links);
  }

  function installScrolledHeader() {
    if (window.__pdScrollHeaderBound) return;
    window.__pdScrollHeaderBound = true;
    const sync = () => {
      const h = document.getElementById("siteHeader");
      if (h) h.classList.toggle("is-scrolled", window.scrollY > 12);
    };
    window.addEventListener("scroll", sync, { passive: true });
    sync();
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
    enhancePasswordInputs();
    buildBreadcrumb();
    buildUnifiedFooter();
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
    if (!user && (path === "/expert.html" || path === "/admin.html" || path === "/profile.html")) {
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
        { href: "/hub.html", key: "nav_hub" },
      ];
    } else if (u.role === "farmer") {
      items = [
        { href: "/", key: "nav_home" },
        { href: "/diagnose.html", key: "nav_diagnose" },
        { href: "/soil.html", key: "nav_soil" },
        { href: "/hub.html", key: "nav_hub" },
        { href: "/cases.html", key: "nav_cases" },
      ];
    } else if (u.role === "engineer") {
      items = [{ href: "/expert.html", key: "nav_consultations" }];
    } else if (u.role === "admin") {
      items = [{ href: "/admin.html", key: "nav_admin" }];
    }
    items.forEach((it) => {
      if (it.key === "nav_hub") {
        container.appendChild(buildHubDropdown(cur));
        return;
      }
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
      const notifEl = buildNotifMenu();
      const topbarInner = document.querySelector("#siteHeader .topbar-inner");
      const burger = document.getElementById("navBurger");
      const oldPinned = document.getElementById("mobilePinnedNotif");
      if (oldPinned) oldPinned.remove();
      const isMobile = window.matchMedia && window.matchMedia("(max-width: 768px)").matches;
      if (isMobile && topbarInner && burger) {
        notifEl.id = "mobilePinnedNotif";
        notifEl.classList.add("is-pinned-mobile");
        topbarInner.insertBefore(notifEl, burger);
      } else {
        actions.appendChild(notifEl);
      }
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
        stopNotifPolling();
        try { sessionStorage.removeItem("pd_user_cache"); } catch (e) {}
        await postJson("/api/auth/logout", {});
        window.location.href = "/login.html";
      });
      menu.appendChild(out);
      account.appendChild(menu);
      account.addEventListener("toggle", () => {
        if (account.open) {
          document.querySelector(".notif-menu[open]")?.removeAttribute("open");
          document.querySelector(".nav-drop.is-open")?.classList.remove("is-open");
        }
      });
      actions.appendChild(account);
    } else {
      actions.appendChild(makeLanguageButton());
      actions.appendChild(makeThemeButton());
      actions.appendChild(makeActionLink("/login.html", "nav_login", "btn-secondary"));
      actions.appendChild(makeActionLink("/register.html", "nav_register", "btn-primary"));
    }
    updateControlLabels();
    enhancePasswordInputs();
    buildBreadcrumb();
    buildUnifiedFooter();
  }

  let notifTimer = null;
  function stopNotifPolling() {
    if (notifTimer) { clearInterval(notifTimer); notifTimer = null; }
  }

  function renderNotifList(host, badge, data) {
    const items = (data && data.notifications) || [];
    const unread = (data && data.unread_count) || 0;
    if (badge) {
      badge.textContent = unread > 9 ? "9+" : String(unread);
      badge.classList.toggle("hidden", unread <= 0);
    }
    if (!host) return;
    host.textContent = "";
    if (!items.length) {
      const empty = document.createElement("p");
      empty.className = "muted";
      empty.style.margin = "0.4rem";
      empty.textContent = state.strings.notif_empty || "No notifications";
      host.appendChild(empty);
      return;
    }
    items.forEach((n) => {
      const btn = document.createElement("button");
      btn.type = "button";
      btn.className = "notif-item" + (n.is_read ? "" : " is-unread");
      const title = document.createElement("div");
      title.textContent = state.strings[n.title] || n.title || "";
      btn.appendChild(title);
      if (n.body) {
        const body = document.createElement("div");
        body.className = "notif-item-meta";
        body.textContent = n.body;
        btn.appendChild(body);
      }
      const time = document.createElement("div");
      time.className = "notif-item-meta";
      time.textContent = String(n.created_at || "").slice(0, 16).replace("T", " ");
      btn.appendChild(time);
      btn.addEventListener("click", async () => {
        btn.classList.remove("is-unread");
        if (!n.is_read) {
          n.is_read = 1;
          await postJson("/api/notifications/read", { id: n.id }).catch(() => {});
        }
        if (badge) {
          const left = host.querySelectorAll(".notif-item.is-unread").length;
          badge.textContent = left > 9 ? "9+" : String(left);
          badge.classList.toggle("hidden", left <= 0);
        }
        const menu = host.closest("details");
        if (menu) menu.removeAttribute("open");
        if (n.link && n.link.startsWith("/")) {
          softNavigate(n.link, true);
        } else {
          refreshNotifications(false);
        }
      });
      host.appendChild(btn);
    });
  }

  async function refreshNotifications(markSeenOnOpen) {
    if (!state.user) return;
    const badge = document.getElementById("notifBadge");
    const host = document.getElementById("notifList");
    if (!badge && !host) return;
    try {
      const res = await fetch("/api/notifications");
      if (!res.ok) return;
      const data = await res.json();
      renderNotifList(host, badge, data);
      if (markSeenOnOpen && data && data.unread_count > 0) {
        badge.textContent = "0";
        badge.classList.add("hidden");
        postJson("/api/notifications/read", {}).catch(() => {});
      }
    } catch (e) {}
  }

  function buildNotifMenu() {
    const details = document.createElement("details");
    details.className = "notif-menu";
    const summary = document.createElement("summary");
    summary.className = "icon-action notif-toggle";
    summary.setAttribute("aria-label", state.strings.notif_title || "Notifications");
    summary.title = state.strings.notif_title || "Notifications";
    const bell = makeSvg("svg", { viewBox: "0 0 24 24", "aria-hidden": "true" });
    bell.appendChild(makeSvg("path", { d: "M18 8a6 6 0 1 0-12 0c0 7-3 9-3 9h18s-3-2-3-9" }));
    bell.appendChild(makeSvg("path", { d: "M13.73 21a2 2 0 0 1-3.46 0" }));
    summary.appendChild(bell);
    const badge = document.createElement("span");
    badge.id = "notifBadge";
    badge.className = "notif-badge hidden";
    badge.textContent = "0";
    summary.appendChild(badge);
    details.appendChild(summary);

    const drop = document.createElement("div");
    drop.className = "notif-dropdown";
    const head = document.createElement("div");
    head.className = "notif-header";
    const hTitle = document.createElement("strong");
    hTitle.textContent = state.strings.notif_title || "Notifications";
    const markAll = document.createElement("button");
    markAll.type = "button";
    markAll.className = "notif-mark-all";
    markAll.textContent = state.strings.notif_mark_all || "Mark all read";
    markAll.addEventListener("click", async () => {
      await postJson("/api/notifications/read", {});
      refreshNotifications();
    });
    head.append(hTitle, markAll);
    const list = document.createElement("div");
    list.id = "notifList";
    drop.append(head, list);
    details.appendChild(drop);

    details.addEventListener("toggle", () => {
      if (details.open) {
        document.querySelector(".account-menu[open]")?.removeAttribute("open");
        refreshNotifications(true);
      }
    });
    stopNotifPolling();
    refreshNotifications(false);
    notifTimer = setInterval(() => refreshNotifications(false), 8000);
    return details;
  }

  function buildHubDropdown(cur) {
    const hubPages = [
      { href: "/diagnose.html", key: "nav_diagnose" },
      { href: "/soil.html", key: "nav_soil" },
      { href: "/weather.html", key: "nav_weather" },
      { href: "/jobs.html", key: "jobs_title" },
      { href: "/market.html", key: "market_title" },
      { href: "/supplies.html", key: "supplies_title" },
      { href: "/support.html", key: "support_title" },
      { href: "/calendar.html", key: "cal_title" },
      { href: "/calc.html", key: "calc_title" },
    ];
    const wrap = document.createElement("div");
    wrap.className = "nav-drop";
    const isHubActive = cur === "/hub.html" || hubPages.some((p) => p.href === cur);
    const link = document.createElement("a");
    link.href = "/hub.html";
    link.className = "nav-drop-toggle" + (isHubActive ? " active" : "");
    link.setAttribute("aria-expanded", "false");
    const lbl = document.createElement("span");
    lbl.textContent = state.strings.nav_hub || "Services Hub";
    const chev = makeSvg("svg", { viewBox: "0 0 20 20", "aria-hidden": "true" });
    chev.appendChild(makeSvg("path", { d: "m5 7 5 5 5-5" }));
    link.append(lbl, chev);
    wrap.appendChild(link);

    const menu = document.createElement("div");
    menu.className = "nav-drop-menu";
    const allLink = document.createElement("a");
    allLink.href = "/hub.html";
    allLink.className = "nav-drop-all" + (cur === "/hub.html" ? " active" : "");
    allLink.textContent = state.strings.nav_hub_all || "View all services";
    allLink.addEventListener("click", () => { wrap.classList.remove("is-open"); link.setAttribute("aria-expanded", "false"); closeMobileNav(); });
    menu.appendChild(allLink);
    hubPages.forEach((p) => {
      const a = document.createElement("a");
      a.href = p.href;
      a.textContent = state.strings[p.key] || p.key;
      if (cur === p.href) a.className = "active";
      a.addEventListener("click", () => { wrap.classList.remove("is-open"); link.setAttribute("aria-expanded", "false"); closeMobileNav(); });
      menu.appendChild(a);
    });
    wrap.appendChild(menu);

    const isDesktopHover = () => window.matchMedia && window.matchMedia("(hover: hover) and (min-width: 900px)").matches;
    link.addEventListener("click", (e) => {
      if (isDesktopHover()) {
        // Desktop: clicking navigates straight to /hub.html while hover opens the dropdown.
        wrap.classList.remove("is-open");
        link.setAttribute("aria-expanded", "false");
        return;
      }
      e.preventDefault();
      e.stopPropagation();
      const open = !wrap.classList.contains("is-open");
      document.querySelector(".notif-menu[open]")?.removeAttribute("open");
      document.querySelector(".account-menu[open]")?.removeAttribute("open");
      wrap.classList.toggle("is-open", open);
      link.setAttribute("aria-expanded", open ? "true" : "false");
    });
    if (isDesktopHover()) {
      let closeTimer = null;
      const openNow = () => {
        if (closeTimer) { clearTimeout(closeTimer); closeTimer = null; }
        document.querySelector(".notif-menu[open]")?.removeAttribute("open");
        document.querySelector(".account-menu[open]")?.removeAttribute("open");
        wrap.classList.add("is-open");
        link.setAttribute("aria-expanded", "true");
      };
      const scheduleClose = () => {
        if (closeTimer) clearTimeout(closeTimer);
        closeTimer = setTimeout(() => {
          wrap.classList.remove("is-open");
          link.setAttribute("aria-expanded", "false");
        }, 280);
      };
      wrap.addEventListener("pointerenter", openNow);
      wrap.addEventListener("pointerleave", scheduleClose);
    }
    return wrap;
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
    button.className = "theme-pill";
    const thumb = document.createElement("span");
    thumb.className = "theme-pill-thumb";
    thumb.setAttribute("aria-hidden", "true");
    const icon = makeSvg("svg", { viewBox: "0 0 24 24", "aria-hidden": "true" });
    if (state.theme === "dark") {
      icon.appendChild(makeSvg("path", { d: "M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z", stroke: "none" }));
    } else {
      icon.appendChild(makeSvg("circle", { cx: "12", cy: "12", r: "4.5" }));
      icon.appendChild(makeSvg("path", { d: "M12 2.5v2m0 15v2M4.9 4.9l1.4 1.4m11.4 11.4 1.4 1.4M2.5 12h2m15 0h2M4.9 19.1l1.4-1.4m11.4-11.4 1.4-1.4", fill: "none" }));
    }
    thumb.appendChild(icon);
    button.appendChild(thumb);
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
    enhancePasswordInputs();
    buildBreadcrumb();
    buildUnifiedFooter();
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
          document.querySelector(".notif-menu[open]")?.removeAttribute("open");
          document.querySelector(".nav-drop.is-open")?.classList.remove("is-open");
        }
      });
    }
    if (!window.__pdMenuCloseBound) {
      window.__pdMenuCloseBound = true;
      document.addEventListener("click", (event) => {
        const target = event.target;
        const notif = document.querySelector(".notif-menu[open]");
        if (notif && (!target || !notif.contains(target))) notif.removeAttribute("open");
        const acc = document.querySelector(".account-menu[open]");
        if (acc && (!target || !acc.contains(target))) acc.removeAttribute("open");
        const navD = document.querySelector(".nav-drop.is-open");
        if (navD && (!target || !navD.contains(target))) {
          navD.classList.remove("is-open");
          navD.querySelector(".nav-drop-toggle")?.setAttribute("aria-expanded", "false");
        }
      });
    }
    const langBtn = document.getElementById("langToggle");
    if (langBtn && !langBtn.dataset.bound) {
      langBtn.dataset.bound = "1";
      langBtn.addEventListener("click", async () => {
        stopSpeaking();
        state.lang = state.lang === "ar" ? "en" : "ar";
        localStorage.setItem("pd_lang", state.lang);
        const res = await fetch("/static/i18n/" + state.lang + ".json?v=76", { cache: "no-store" });
        state.strings = await res.json();
        try { sessionStorage.setItem("pd_i18n_v76_" + state.lang, JSON.stringify(state.strings)); } catch (e) {}
        applyStrings();
        buildRoleNav();
        buildBreadcrumb(true);
        buildUnifiedFooter(true);
        renderMobileBottomNav();
        refreshChatLabels();
        if (chatState.history.length === 0) resetChatMessages();
        const cb = onChange || activeLangCallback;
        bindHeaderControls(cb);
        closeMobileNav();
        if (cb) cb();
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

  function runIntroSplash() {
    if (window.location.pathname !== "/" && window.location.pathname !== "/index.html") return;
    if (window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;
    try {
      if (sessionStorage.getItem("rq_intro_done")) return;
      sessionStorage.setItem("rq_intro_done", "1");
    } catch (e) { return; }
    if (document.getElementById("rqIntroSplash")) return;

    const splash = document.createElement("div");
    splash.id = "rqIntroSplash";
    splash.className = "rq-intro";
    splash.setAttribute("aria-hidden", "true");

    const inner = document.createElement("div");
    inner.className = "rq-intro-inner";

    const logo = makeSvg("svg", { viewBox: "0 0 36 36", fill: "none", class: "rq-intro-logo" });
    logo.appendChild(makeSvg("rect", { width: "36", height: "36", rx: "10", fill: "#1a6849" }));
    logo.appendChild(makeSvg("path", { d: "M18 28.5c-5.8-1.8-9.5-6.6-9.5-12.3 3.7.4 7.3 2.5 9.5 6.1 2.2-3.6 5.8-5.7 9.5-6.1 0 5.7-3.7 10.5-9.5 12.3Z", fill: "#f7faf8" }));
    logo.appendChild(makeSvg("path", { d: "M18 21.8c-1.8-2.8-2.4-6 0-10.2 2.4 4.2 1.8 7.4 0 10.2Z", fill: "#e5ab2d" }));
    logo.appendChild(makeSvg("circle", { cx: "18", cy: "8.2", r: "2.2", fill: "#f5c654" }));

    const title = document.createElement("span");
    title.className = "rq-intro-title";
    title.textContent = state.strings.app_title || (state.lang === "en" ? "Thimar" : "ثمار");

    const bar = document.createElement("div");
    bar.className = "rq-intro-bar";
    const fill = document.createElement("div");
    fill.className = "rq-intro-bar-fill";
    bar.appendChild(fill);

    inner.append(logo, title, bar);
    splash.appendChild(inner);
    document.body.appendChild(splash);

    setTimeout(() => { splash.classList.add("is-leaving"); }, 1950);
    setTimeout(() => { splash.remove(); }, 2600);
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
    document.querySelectorAll(".bento-grid .bento-card, .steps-grid .step-card").forEach((card, i) => {
      card.style.setProperty("--stagger-i", String(i));
    });
    // Subtle count-up for numeric stats when visible
    if (!prefersLessMotion) {
      const statNodes = document.querySelectorAll(".live-stat strong");
      const animateCount = (el) => {
        if (el.dataset.counted) return;
        const raw = el.textContent.replace(/[^\d٠-٩]/g, "");
        if (!raw) return;
        const norm = raw.replace(/[٠-٩]/g, (d) => "٠١٢٣٤٥٦٧٨٩".indexOf(d));
        const target = parseInt(norm, 10);
        if (!target || target <= 0) return;
        el.dataset.counted = "1";
        const fmt = new Intl.NumberFormat(state.lang === "ar" ? "ar" : "en");
        const start = performance.now();
        const dur = 750;
        const tick = (now) => {
          const p = Math.min(1, (now - start) / dur);
          const eased = 1 - Math.pow(1 - p, 3);
          el.textContent = fmt.format(Math.round(target * eased));
          if (p < 1) requestAnimationFrame(tick);
        };
        requestAnimationFrame(tick);
      };
      if ("IntersectionObserver" in window) {
        const sio = new IntersectionObserver((entries) => {
          entries.forEach((en) => { if (en.isIntersecting) { animateCount(en.target); sio.unobserve(en.target); } });
        }, { threshold: 0.3 });
        statNodes.forEach((s) => sio.observe(s));
      }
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

  async function loadCachedJson(cacheKey, url) {
    try {
      const hit = sessionStorage.getItem(cacheKey);
      if (hit) return JSON.parse(hit);
    } catch (e) {}
    const res = await fetch(url);
    if (!res.ok) return null;
    const data = await res.json();
    try { sessionStorage.setItem(cacheKey, JSON.stringify(data)); } catch (e) {}
    return data;
  }

  const prefetched = new Set();
  function installPrefetch() {
    document.addEventListener("pointerover", (e) => {
      const a = e.target && e.target.closest ? e.target.closest("a[href]") : null;
      if (!a) return;
      const href = a.getAttribute("href");
      if (!href || !href.startsWith("/") || href.startsWith("/api/") || prefetched.has(href)) return;
      prefetched.add(href);
      const link = document.createElement("link");
      link.rel = "prefetch";
      link.href = href;
      document.head.appendChild(link);
    }, { passive: true });
  }

  function onReady(fn) {
    if (document.readyState === "loading") {
      document.addEventListener("DOMContentLoaded", fn, { once: true });
    } else {
      fn();
    }
  }

  function setRouteBar(phase) {
    let bar = document.getElementById("pdRouteBar");
    if (!bar) {
      bar = document.createElement("div");
      bar.id = "pdRouteBar";
      bar.className = "pd-route-bar";
      document.body.appendChild(bar);
    }
    if (phase === "start") {
      bar.classList.remove("is-done");
      bar.classList.add("is-active");
    } else {
      bar.classList.remove("is-active");
      bar.classList.add("is-done");
      setTimeout(() => bar.classList.remove("is-done"), 260);
    }
  }

  function installScrollTop() {
    if (window.__pdScrollTopBound) return;
    window.__pdScrollTopBound = true;
    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = "pd-scroll-top no-print";
    btn.setAttribute("aria-label", state.strings.btn_back_to_top || "Back to top");
    const svg = makeSvg("svg", { viewBox: "0 0 24 24", "aria-hidden": "true" });
    svg.appendChild(makeSvg("path", { d: "M12 19V5M5 12l7-7 7 7" }));
    btn.appendChild(svg);
    btn.addEventListener("click", () => window.scrollTo({ top: 0, behavior: "smooth" }));
    document.body.appendChild(btn);
    window.addEventListener("scroll", () => {
      btn.classList.toggle("is-visible", window.scrollY > 360);
    }, { passive: true });
  }

  let softNavigating = false;
  async function softNavigate(url, push) {
    if (softNavigating) return;
    stopSpeaking();
    const targetPath = String(url || "").split("?")[0].split("#")[0];
    if (targetPath !== "/diagnose.html" && typeof setChatContext === "function") {
      setChatContext(null);
    }
    softNavigating = true;
    setRouteBar("start");
    document.documentElement.dataset.pdReady = "0";
    try {
      window.dispatchEvent(new Event("pd:leave"));
      closeMobileNav();
      const res = await fetch(url, { headers: { "X-Requested-With": "fetch" } });
      if (!res.ok) { window.location.href = url; return; }
      const html = await res.text();
      const doc = new DOMParser().parseFromString(html, "text/html");
      const newHeader = doc.getElementById("siteHeader");
      const newFooter = doc.querySelector("footer.site-footer");
      const curHeader = document.getElementById("siteHeader");
      const curFooter = document.querySelector("footer.site-footer");
      if (!newHeader || !newFooter || !curHeader || !curFooter) {
        window.location.href = url;
        return;
      }

      document.title = doc.title;
      let node = curHeader.nextSibling;
      while (node && node !== curFooter) {
        const next = node.nextSibling;
        node.parentNode.removeChild(node);
        node = next;
      }
      let srcNode = newHeader.nextSibling;
      while (srcNode && srcNode !== newFooter) {
        const nextSrc = srcNode.nextSibling;
        if (srcNode.nodeType === 1) {
          curFooter.parentNode.insertBefore(document.importNode(srcNode, true), curFooter);
        }
        srcNode = nextSrc;
      }

      if (push) history.pushState({ pdUrl: url }, "", url);
      window.scrollTo(0, 0);
      applyStrings();
      buildRoleNav();
      renderMobileBottomNav();
      bindHeaderControls();
      refreshNotifications(false);

      document.querySelectorAll("script[data-pd-soft]").forEach((s) => s.remove());
      const scripts = Array.from(doc.querySelectorAll("script[src]"))
        .map((s) => s.getAttribute("src"))
        .filter((src) => src && !src.includes("common.js"));
      for (const src of scripts) {
        await new Promise((resolve) => {
          const sc = document.createElement("script");
          sc.src = src;
          sc.setAttribute("data-pd-soft", "1");
          sc.onload = resolve;
          sc.onerror = resolve;
          document.body.appendChild(sc);
        });
      }
    } catch (e) {
      window.location.href = url;
    } finally {
      setRouteBar("done");
      document.documentElement.dataset.pdReady = "1";
      softNavigating = false;
    }
  }

  function installSoftRouter() {
    if (window.__pdRouterInstalled) return;
    window.__pdRouterInstalled = true;
    document.documentElement.dataset.pdReady = "1";
    setTimeout(() => {
      ["/diagnose.html", "/soil.html", "/static/js/diagnose.js?v=60", "/static/js/soil.js?v=60"].forEach((u) => {
        if (prefetched.has(u)) return;
        prefetched.add(u);
        const l = document.createElement("link");
        l.rel = "prefetch";
        l.href = u;
        document.head.appendChild(l);
      });
    }, 600);
    document.addEventListener("click", (e) => {
      if (e.defaultPrevented || e.button !== 0 || e.ctrlKey || e.metaKey || e.shiftKey || e.altKey) return;
      const a = e.target && e.target.closest ? e.target.closest("a[href]") : null;
      if (!a || a.target === "_blank" || a.hasAttribute("download")) return;
      const href = a.getAttribute("href");
      if (!href || !href.startsWith("/") || href.startsWith("/api/") || href.startsWith("/thumbnails/")) return;
      if (href === window.location.pathname + window.location.search) return;
      e.preventDefault();
      softNavigate(href, true);
    });
    window.addEventListener("popstate", () => {
      softNavigate(window.location.pathname + window.location.search, false);
    });
  }

  async function initCommon(onChange) {
    if (onChange) activeLangCallback = onChange;
    applyThemeAndMotion();
    runIntroSplash();
    if ("serviceWorker" in navigator) {
      navigator.serviceWorker.register("/sw.js").catch(() => {});
    }
    installPrefetch();
    installSoftRouter();
    installScrollTop();
    installScrolledHeader();
    let cachedTr = null;
    let cachedLbl = null;
    let cachedUser = null;
    try {
      const t = sessionStorage.getItem("pd_i18n_v76_" + state.lang);
      const l = sessionStorage.getItem("pd_labels_v59");
      const u = sessionStorage.getItem("pd_user_cache");
      if (t) cachedTr = JSON.parse(t);
      if (l) cachedLbl = JSON.parse(l);
      if (u) cachedUser = JSON.parse(u);
    } catch (e) {}

    if (cachedTr) {
      state.strings = cachedTr;
      state.labelMap = (cachedLbl && cachedLbl.labels) || {};
      state.user = cachedUser;
      applyStrings();
      runIntroSplash();
      if (enforceRoleRedirect(state.user)) return state;
      buildRoleNav();
      renderMobileBottomNav();
      bindHeaderControls(onChange);
      initMotion();
      installAssistantChat();
      // Refresh auth state in the background so page buttons bind in 0ms.
      fetch("/api/auth/me").then(async (meRes) => {
        const freshUser = meRes.ok ? (await meRes.json()).user : null;
        try {
          if (freshUser) sessionStorage.setItem("pd_user_cache", JSON.stringify(freshUser));
          else sessionStorage.removeItem("pd_user_cache");
        } catch (e) {}
        const changed = (freshUser ? freshUser.id : null) !== (state.user ? state.user.id : null)
          || (freshUser && state.user && freshUser.engineer_status !== state.user.engineer_status);
        state.user = freshUser;
        if (changed) {
          if (enforceRoleRedirect(state.user)) return;
          buildRoleNav();
          bindHeaderControls(onChange);
          if (onChange) onChange();
        }
        if (state.user) refreshNotifications(false);
      }).catch(() => {});
      return state;
    }

    const [trData, lblData, meRes] = await Promise.all([
      cachedTr ? Promise.resolve(cachedTr) : loadCachedJson("pd_i18n_v76_" + state.lang, "/static/i18n/" + state.lang + ".json?v=76"),
      cachedLbl ? Promise.resolve(cachedLbl) : loadCachedJson("pd_labels_v59", "/api/labels"),
      fetch("/api/auth/me"),
    ]);
    state.strings = trData || {};
    state.labelMap = (lblData && lblData.labels) || {};
    state.user = meRes.ok ? (await meRes.json()).user : null;
    try {
      if (state.user) sessionStorage.setItem("pd_user_cache", JSON.stringify(state.user));
      else sessionStorage.removeItem("pd_user_cache");
    } catch (e) {}
    applyStrings();
    runIntroSplash();
    if (enforceRoleRedirect(state.user)) return state;
    buildRoleNav();
    renderMobileBottomNav();
    bindHeaderControls(onChange);
    initMotion();
    installAssistantChat();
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

  function validateFields(checks, errEl) {
    const missing = [];
    let firstEl = null;
    checks.forEach(({ id, label, test }) => {
      const el = document.getElementById(id);
      if (!el) return;
      const val = String(el.value || "").trim();
      const ok = test ? Boolean(test(val)) : val.length > 0;
      el.classList.toggle("is-invalid", !ok);
      if (!ok) {
        missing.push(label);
        if (!firstEl) firstEl = el;
      }
      if (!el.dataset.valBound) {
        el.dataset.valBound = "1";
        el.addEventListener("input", () => el.classList.remove("is-invalid"));
        el.addEventListener("change", () => el.classList.remove("is-invalid"));
      }
    });
    if (missing.length) {
      if (errEl) {
        const prefix = state.strings.err_missing_fields_list || "Please fill in:";
        errEl.textContent = prefix + " " + missing.join("، ");
        errEl.classList.remove("hidden");
      }
      if (firstEl) firstEl.focus();
      return false;
    }
    if (errEl) errEl.classList.add("hidden");
    return true;
  }

  function phoneToWhatsApp(raw) {
    const digits = String(raw || "").replace(/[^\d]/g, "");
    if (!digits) return "";
    if (digits.startsWith("20")) return "https://wa.me/" + digits;
    if (digits.startsWith("0")) return "https://wa.me/2" + digits;
    return "https://wa.me/20" + digits;
  }

  function makeContactBar(phone) {
    const bar = document.createElement("div");
    bar.className = "contact-actions";
    const cleanTel = String(phone || "").replace(/[^\d+]/g, "");
    const call = document.createElement("a");
    call.href = "tel:" + cleanTel;
    call.className = "btn btn-secondary";
    const callLbl = document.createElement("span");
    callLbl.textContent = (state.strings.btn_call || "Call") + ": ";
    const callNum = document.createElement("bdi");
    callNum.dir = "ltr";
    callNum.textContent = phone;
    call.append(callLbl, callNum);
    bar.appendChild(call);
    const waUrl = phoneToWhatsApp(phone);
    if (waUrl) {
      const wa = document.createElement("a");
      wa.href = waUrl;
      wa.target = "_blank";
      wa.rel = "noopener noreferrer";
      wa.className = "btn btn-whatsapp";
      wa.textContent = state.strings.btn_whatsapp || "WhatsApp";
      bar.appendChild(wa);
    }
    const copy = document.createElement("button");
    copy.type = "button";
    copy.className = "btn btn-secondary";
    copy.textContent = state.strings.btn_copy || "Copy";
    copy.addEventListener("click", async () => {
      try {
        await navigator.clipboard.writeText(String(phone || ""));
        showToast(state.strings.copied_ok || "Copied!");
      } catch (e) {}
    });
    bar.appendChild(copy);
    return bar;
  }

  // --- Free bilingual Read-Aloud (server MP3 for Arabic so it works on every device + Web Speech for English) ---
  let activeListenBtn = null;
  let activeAudio = null;
  let ttsSessionId = 0;

  function updateListenBtnLabel(btn, speaking) {
    if (!btn) return;
    btn.classList.toggle("is-speaking", speaking);
    btn.setAttribute("aria-pressed", speaking ? "true" : "false");
    btn.textContent = "";
    const svg = makeSvg("svg", { viewBox: "0 0 24 24", width: "17", height: "17", fill: "none", stroke: "currentColor", "stroke-width": "2", "aria-hidden": "true" });
    if (speaking) {
      svg.appendChild(makeSvg("rect", { x: "6", y: "6", width: "12", height: "12", rx: "2" }));
    } else {
      svg.appendChild(makeSvg("polygon", { points: "11 5 6 9 2 9 2 15 6 15 11 19 11 5" }));
      svg.appendChild(makeSvg("path", { d: "M15.54 8.46a5 5 0 0 1 0 7.07M19.07 4.93a10 10 0 0 1 0 14.14" }));
    }
    const lbl = document.createElement("span");
    lbl.textContent = speaking
      ? (state.strings.btn_stop_listen || (state.lang === "ar" ? "إيقاف الصوت" : "Stop"))
      : (state.strings.btn_listen || (state.lang === "ar" ? "استمع" : "Listen"));
    btn.append(svg, lbl);
  }

  function stopSpeaking() {
    ttsSessionId += 1;
    if (activeAudio) {
      try { activeAudio.pause(); activeAudio.src = ""; } catch (e) {}
      activeAudio = null;
    }
    if (typeof window !== "undefined" && "speechSynthesis" in window) {
      try { window.speechSynthesis.cancel(); } catch (e) {}
    }
    if (activeListenBtn) {
      updateListenBtnLabel(activeListenBtn, false);
      activeListenBtn = null;
    }
  }

  function pickBestVoice(lang) {
    const voices = (window.speechSynthesis && window.speechSynthesis.getVoices) ? window.speechSynthesis.getVoices() : [];
    if (!voices.length) return null;
    if (lang === "ar") {
      // Priority: explicit Egyptian Arabic -> Natural/named Egyptian voices -> any Arabic voice
      return voices.find((v) => /^ar[-_]EG/i.test(v.lang))
        || voices.find((v) => /^ar/i.test(v.lang) && /egypt|salma|shakir|hoda|natural|google/i.test(v.name))
        || voices.find((v) => /^ar/i.test(v.lang))
        || null;
    }
    return voices.find((v) => /^en[-_](US|GB)/i.test(v.lang) && /natural|google|samantha|aria|jenny/i.test(v.name))
      || voices.find((v) => /^en[-_](US|GB)/i.test(v.lang))
      || voices.find((v) => /^en/i.test(v.lang))
      || null;
  }

  function cleanSpeechText(raw) {
    let s = String(raw || "")
      .replace(/[\u2022•|]/g, "، ")
      .replace(/[—–]/g, "، ")
      .replace(/[:;]/g, " ")
      .replace(/\s+/g, " ")
      .trim();
    if (state.lang === "ar") {
      s = s
        .replace(/(\d+)\s*\/\s*100/g, "$1 مِن مِيَّة")
        .replace(/°\s*C/gi, " دَرَجَة")
        .replace(/%/g, " في المِيَّة ")
        .replace(/km\/h/gi, " كيلومتر في الساعة ")
        .replace(/\bGPS\b/gi, "المَوقِع")
        .replace(/\bAI\b/gi, "الذكاء الاصطناعي")
        .replace(/\bpH\b/gi, "حُموضَة التُّربَة")
        .replace(/\bmm\b/gi, "مِلّي")
        .replace(/\bNPK\b/gi, "العناصر الغذائية")
        .replace(/\bEC\b/gi, "الملوحة");
    }
    return s.replace(/\s+/g, " ").trim().slice(0, 2150);
  }

  function splitForTts(text, maxLen) {
    const sents = text.split(/(?<=[.؟!،])\s+/).map((x) => x.trim()).filter(Boolean);
    const out = [];
    let cur = "";
    sents.forEach((s) => {
      if (!cur) cur = s;
      else if (cur.length + s.length + 1 <= maxLen) cur += " " + s;
      else { out.push(cur); cur = s; }
    });
    if (cur) out.push(cur);
    return out.length ? out : [text];
  }

  function speakText(rawText, btn) {
    if (btn && activeListenBtn === btn) {
      stopSpeaking();
      return;
    }
    // Single clean request avoids burning Gemini free-tier RPM limits across multiple chunks.
    const text = cleanSpeechText(rawText).slice(0, 1400);
    if (!text) {
      showToast(state.lang === "ar" ? "لا يوجد نص للقراءة حالياً." : "Nothing to read yet.", "warn");
      return;
    }
    stopSpeaking();
    const mySession = ttsSessionId;

    const finish = () => {
      if (mySession !== ttsSessionId) return;
      activeAudio = null;
      if (activeListenBtn === btn) {
        updateListenBtnLabel(btn, false);
        activeListenBtn = null;
      }
    };

    activeListenBtn = btn || null;
    if (activeListenBtn) {
      updateListenBtnLabel(activeListenBtn, true);
      const span = activeListenBtn.querySelector("span");
      if (span) span.textContent = state.lang === "ar" ? "جاري تجهيز الصوت..." : "Preparing audio...";
    }

    const url = "/api/tts?lang=" + encodeURIComponent(state.lang) + "&text=" + encodeURIComponent(text);
    fetch(url)
      .then((r) => {
        if (!r.ok) throw new Error("TTS_" + r.status);
        return r.blob();
      })
      .then((blob) => {
        if (mySession !== ttsSessionId) return;
        const objUrl = URL.createObjectURL(blob);
        const audio = new Audio(objUrl);
        activeAudio = audio;
        if (activeListenBtn === btn) updateListenBtnLabel(btn, true);
        audio.onended = () => {
          try { URL.revokeObjectURL(objUrl); } catch (e) {}
          finish();
        };
        audio.onerror = () => {
          try { URL.revokeObjectURL(objUrl); } catch (e) {}
          finish();
          showToast(state.lang === "ar" ? "تعذر تشغيل الصوت حالياً، جرب مرة تانية." : "Could not play audio right now.", "warn");
        };
        return audio.play();
      })
      .catch(() => {
        if (mySession !== ttsSessionId) return;
        finish();
        showToast(state.lang === "ar" ? "تعذر تشغيل الصوت حالياً، جرب مرة تانية." : "Could not play audio right now.", "warn");
      });
  }

  function bindListenButton(btnId, getTextFn) {
    const btn = document.getElementById(btnId);
    if (!btn) return;
    updateListenBtnLabel(btn, false);
    if (btn.dataset.ttsBound) return;
    btn.dataset.ttsBound = "1";
    btn.addEventListener("click", () => {
      const txt = typeof getTextFn === "function" ? getTextFn() : "";
      speakText(txt, btn);
    });
  }

  // --- Floating Thimar Smart Assistant (Gemini LLM chatbot, strictly advisory) ---
  let chatState = {
    mounted: false,
    open: false,
    busy: false,
    history: [],
    context: null,
    els: null,
  };

  function trChat(key, fallback) {
    return (state.strings && state.strings[key]) || fallback;
  }

  function renderChatContext() {
    if (!chatState.els) return;
    const { ctxBar, chipHost } = chatState.els;
    if (chatState.context && chatState.context.display_name) {
      ctxBar.textContent = trChat("chatbot_ctx_badge", "Using current diagnosis") + ": " + chatState.context.display_name;
      ctxBar.classList.remove("hidden");
    } else {
      ctxBar.classList.add("hidden");
    }
    chipHost.replaceChildren();
    const chips = [];
    if (chatState.context && chatState.context.display_name) {
      chips.push(trChat("chatbot_chip_ctx", "Explain this diagnosis simply"));
    }
    chips.push(
      trChat("chatbot_chip_1", "Best time to spray?"),
      trChat("chatbot_chip_2", "Early vs. late blight differences?"),
      trChat("chatbot_chip_3", "Summer tomato irrigation tips")
    );
    chips.slice(0, 3).forEach((label) => {
      const b = document.createElement("button");
      b.type = "button";
      b.className = "rq-chat-chip";
      b.textContent = label;
      b.addEventListener("click", () => sendChatMessage(label));
      chipHost.appendChild(b);
    });
  }

  function appendChatMsg(role, text, addListen) {
    if (!chatState.els) return null;
    const wrap = document.createElement("div");
    wrap.className = "rq-chat-msg " + (role === "user" ? "user" : "bot");
    const body = document.createElement("div");
    body.textContent = text;
    wrap.appendChild(body);
    if (addListen && role !== "user") {
      const acts = document.createElement("div");
      acts.className = "rq-chat-msg-actions";
      const lb = document.createElement("button");
      lb.type = "button";
      lb.className = "rq-chat-listen";
      const sp = document.createElement("span");
      sp.textContent = trChat("chatbot_listen", "Listen");
      lb.appendChild(sp);
      lb.addEventListener("click", () => speakText(text, lb));
      acts.appendChild(lb);
      wrap.appendChild(acts);
    }
    chatState.els.msgs.appendChild(wrap);
    chatState.els.msgs.scrollTop = chatState.els.msgs.scrollHeight;
    return wrap;
  }

  function resetChatMessages() {
    if (!chatState.els) return;
    chatState.history = [];
    chatState.els.msgs.replaceChildren();
    appendChatMsg("bot", trChat("chatbot_welcome", "Welcome to Thimar!"), false);
  }

  function refreshChatLabels() {
    if (!chatState.els) return;
    chatState.els.fabLabel.textContent = trChat("chatbot_fab_label", "Ask Thimar AI");
    chatState.els.fab.setAttribute("aria-label", trChat("chatbot_fab_label", "Ask Thimar AI"));
    chatState.els.title.textContent = trChat("chatbot_title", "Thimar Smart Assistant");
    chatState.els.sub.textContent = trChat("chatbot_subtitle", "Instant crop guidance");
    chatState.els.clearBtn.setAttribute("title", trChat("chatbot_clear", "New chat"));
    chatState.els.clearBtn.setAttribute("aria-label", trChat("chatbot_clear", "New chat"));
    chatState.els.closeBtn.setAttribute("title", trChat("chatbot_close", "Close"));
    chatState.els.closeBtn.setAttribute("aria-label", trChat("chatbot_close", "Close"));
    chatState.els.input.placeholder = trChat("chatbot_placeholder", "Type your farming question...");
    chatState.els.sendBtn.textContent = trChat("chatbot_send", "Send");
    chatState.els.note.textContent = trChat("chatbot_disclaimer", "");
    renderChatContext();
  }

  function sendChatMessage(rawText) {
    if (!chatState.els || chatState.busy) return;
    const msg = String(rawText || "").trim();
    if (!msg) return;
    chatState.els.input.value = "";
    chatState.busy = true;
    chatState.els.sendBtn.disabled = true;
    appendChatMsg("user", msg, false);
    const thinkingEl = appendChatMsg("bot", trChat("chatbot_thinking", "Thinking..."), false);

    const curPath = window.location.pathname || "/";
    postJson("/api/chat", {
      message: msg,
      lang: state.lang,
      page: curPath,
      history: chatState.history.slice(-8),
      context: (curPath === "/diagnose.html" && chatState.context) ? chatState.context : undefined,
    })
      .then(async (r) => {
        const data = await r.json().catch(() => ({}));
        if (!r.ok || !data.reply) throw new Error(data.error_code || "CHAT_ERR");
        if (thinkingEl) thinkingEl.remove();
        chatState.history.push({ role: "user", text: msg });
        chatState.history.push({ role: "model", text: data.reply });
        if (chatState.history.length > 16) chatState.history = chatState.history.slice(-16);
        appendChatMsg("bot", data.reply, true);
      })
      .catch(() => {
        if (thinkingEl) thinkingEl.remove();
        appendChatMsg("bot", trChat("chatbot_err", "Could not reach the assistant right now."), false);
      })
      .finally(() => {
        chatState.busy = false;
        if (chatState.els) chatState.els.sendBtn.disabled = false;
      });
  }

  function setChatContext(ctx) {
    chatState.context = ctx && (ctx.label || ctx.display_name) ? ctx : null;
    renderChatContext();
  }

  function installAssistantChat() {
    if (chatState.mounted) {
      refreshChatLabels();
      return;
    }
    chatState.mounted = true;

    const fab = document.createElement("button");
    fab.type = "button";
    fab.className = "rq-chat-fab no-print";
    const svgNS = "http://www.w3.org/2000/svg";
    const svg = document.createElementNS(svgNS, "svg");
    svg.setAttribute("viewBox", "0 0 24 24");
    svg.setAttribute("fill", "none");
    svg.setAttribute("stroke", "currentColor");
    svg.setAttribute("stroke-width", "2");
    svg.setAttribute("stroke-linecap", "round");
    svg.setAttribute("stroke-linejoin", "round");
    const p = document.createElementNS(svgNS, "path");
    p.setAttribute("d", "M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z");
    svg.appendChild(p);
    const fabLabel = document.createElement("span");
    fab.appendChild(svg);
    fab.appendChild(fabLabel);

    const panel = document.createElement("section");
    panel.className = "rq-chat-panel hidden no-print";
    panel.setAttribute("role", "dialog");

    const head = document.createElement("div");
    head.className = "rq-chat-head";
    const headInfo = document.createElement("div");
    headInfo.className = "rq-chat-head-info";
    const title = document.createElement("div");
    title.className = "rq-chat-title";
    const sub = document.createElement("div");
    sub.className = "rq-chat-sub";
    headInfo.appendChild(title);
    headInfo.appendChild(sub);
    const headActs = document.createElement("div");
    headActs.className = "rq-chat-head-actions";
    const clearBtn = document.createElement("button");
    clearBtn.type = "button";
    clearBtn.className = "rq-chat-icon-btn";
    clearBtn.textContent = "↻";
    const closeBtn = document.createElement("button");
    closeBtn.type = "button";
    closeBtn.className = "rq-chat-icon-btn";
    closeBtn.textContent = "×";
    headActs.appendChild(clearBtn);
    headActs.appendChild(closeBtn);
    head.appendChild(headInfo);
    head.appendChild(headActs);

    const ctxBar = document.createElement("div");
    ctxBar.className = "rq-chat-ctx hidden";

    const msgs = document.createElement("div");
    msgs.className = "rq-chat-msgs";

    const chipHost = document.createElement("div");
    chipHost.className = "rq-chat-chips";

    const form = document.createElement("form");
    form.className = "rq-chat-form";
    const input = document.createElement("input");
    input.type = "text";
    input.className = "rq-chat-input";
    input.maxLength = 1000;
    const sendBtn = document.createElement("button");
    sendBtn.type = "submit";
    sendBtn.className = "rq-chat-send";
    form.appendChild(input);
    form.appendChild(sendBtn);

    const note = document.createElement("div");
    note.className = "rq-chat-note";

    panel.appendChild(head);
    panel.appendChild(ctxBar);
    panel.appendChild(msgs);
    panel.appendChild(chipHost);
    panel.appendChild(form);
    panel.appendChild(note);

    document.body.appendChild(fab);
    document.body.appendChild(panel);

    chatState.els = { fab, fabLabel, panel, title, sub, clearBtn, closeBtn, ctxBar, msgs, chipHost, input, sendBtn, note };

    const toggle = (open) => {
      chatState.open = open;
      panel.classList.toggle("hidden", !open);
      if (open) setTimeout(() => input.focus(), 60);
    };
    fab.addEventListener("click", () => toggle(!chatState.open));
    closeBtn.addEventListener("click", () => toggle(false));
    clearBtn.addEventListener("click", () => resetChatMessages());
    form.addEventListener("submit", (e) => {
      e.preventDefault();
      sendChatMessage(input.value);
    });
    document.addEventListener("keydown", (e) => {
      if (e.key === "Escape" && chatState.open) toggle(false);
    });

    refreshChatLabels();
    resetChatMessages();
  }

  // --- Native app-style mobile bottom navigation bar (<=768px only) ---
  function renderMobileBottomNav() {
    let nav = document.getElementById("rqMobileBottomNav");
    if (!nav) {
      nav = document.createElement("nav");
      nav.id = "rqMobileBottomNav";
      nav.className = "rq-bnav no-print";
      nav.setAttribute("aria-label", state.strings.nav_main || "Main navigation");
      document.body.appendChild(nav);
    }
    const role = state.user ? state.user.role : "";
    let items;
    if (role === "engineer") {
      items = [
        { href: "/expert.html", label: trChat("bnav_expert", "Consults"), icon: "chat" },
        { href: "/profile.html", label: trChat("bnav_profile", "Profile"), icon: "user" },
      ];
    } else if (role === "admin") {
      items = [
        { href: "/admin.html", label: trChat("bnav_admin", "Admin"), icon: "grid" },
        { href: "/profile.html", label: trChat("bnav_profile", "Profile"), icon: "user" },
      ];
    } else {
      items = [
        { href: "/", label: trChat("bnav_home", "Home"), icon: "home" },
        { href: "/diagnose.html", label: trChat("bnav_scan", "Scan"), icon: "scan" },
        { href: "/hub.html", label: trChat("bnav_hub", "Services"), icon: "grid" },
        { href: "/cases.html", label: trChat("bnav_cases", "Cases"), icon: "chat" },
      ];
    }
    nav.style.gridTemplateColumns = "repeat(" + items.length + ", minmax(0, 1fr))";

    const iconPaths = {
      home: ["M3 10.5 12 3l9 7.5", "M5 9.5V20h14V9.5"],
      scan: ["M4 7V4h3", "M20 7V4h-3", "M4 17v3h3", "M20 17v3h-3", "M7 12h10"],
      sprout: ["M12 22V12", "M12 12C12 7 7 4 3 4c0 5 3 8 9 8Z", "M12 12c0-5 5-8 9-8 0 5-3 8-9 8Z"],
      grid: ["M4 4h7v7H4z", "M13 4h7v7h-7z", "M4 13h7v7H4z", "M13 13h7v7h-7z"],
      chat: ["M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z"],
      user: ["M20 21v-2a4 4 0 0 0-4-4H8a4 4 0 0 0-4 4v2", "M12 11a4 4 0 1 0 0-8 4 4 0 0 0 0 8Z"],
    };

    const curPath = (window.location.pathname || "/").replace(/\/index\.html$/, "/");
    const svgNS = "http://www.w3.org/2000/svg";
    nav.replaceChildren();
    items.forEach((it) => {
      const a = document.createElement("a");
      a.href = it.href;
      a.className = "rq-bnav-item";
      const isAct = (it.href === "/" && curPath === "/")
        || (it.href !== "/" && curPath === it.href);
      if (isAct) a.classList.add("is-active");
      const svg = document.createElementNS(svgNS, "svg");
      svg.setAttribute("viewBox", "0 0 24 24");
      svg.setAttribute("aria-hidden", "true");
      (iconPaths[it.icon] || iconPaths.home).forEach((d) => {
        const p = document.createElementNS(svgNS, "path");
        p.setAttribute("d", d);
        svg.appendChild(p);
      });
      const lbl = document.createElement("span");
      lbl.textContent = it.label;
      a.append(svg, lbl);
      nav.appendChild(a);
    });
  }

  return { state, initCommon, onReady, displayLabel, translateError, postJson, showToast, applyStrings, openLightbox, validateFields, makeContactBar, speakText, stopSpeaking, bindListenButton, setChatContext };
})();
