/* What it does: Handles separate login.html and register.html (with engineer ID card upload). */
(function () {
  function getSafeNext() {
    const raw = new URLSearchParams(window.location.search).get("next") || "";
    if (raw.startsWith("/") && !raw.startsWith("//") && !raw.startsWith("/login") && !raw.startsWith("/register")) {
      return raw;
    }
    return "";
  }

  PD.onReady(async () => {
    await PD.initCommon();
    const safeNext = getSafeNext();
    if (safeNext) {
      document.querySelectorAll('a[href="/register.html"], a[href="/login.html"]').forEach((a) => {
        a.href = a.getAttribute("href") + "?next=" + encodeURIComponent(safeNext);
      });
    }

    const loginBtn = document.getElementById("loginBtn");
    if (loginBtn) {
      const doLogin = async () => {
        if (loginBtn.disabled) return;
        const err = document.getElementById("loginErr");
        err.classList.add("hidden");
        const prevTxt = loginBtn.textContent;
        loginBtn.disabled = true;
        loginBtn.textContent = PD.state.strings.msg_sending || "...";
        try {
          const resp = await PD.postJson("/api/auth/login", {
            username: document.getElementById("loginUser").value,
            password: document.getElementById("loginPass").value,
          });
          const data = await resp.json();
          if (!resp.ok) {
            err.textContent = PD.translateError(data.error_code);
            err.classList.remove("hidden");
            loginBtn.disabled = false;
            loginBtn.textContent = prevTxt;
            return;
          }
          const u = data.user;
          try { sessionStorage.setItem("pd_user_cache", JSON.stringify(u)); } catch (e) {}
          if (u.role === "admin") window.location.href = "/admin.html";
          else if (u.role === "engineer") window.location.href = "/expert.html";
          else window.location.href = safeNext || "/cases.html";
        } catch (e) {
          err.textContent = PD.translateError("network");
          err.classList.remove("hidden");
          loginBtn.disabled = false;
          loginBtn.textContent = prevTxt;
        }
      };
      loginBtn.addEventListener("click", doLogin);
      ["loginUser", "loginPass"].forEach((id) => {
        const el = document.getElementById(id);
        if (el) el.addEventListener("keydown", (e) => { if (e.key === "Enter") doLogin(); });
      });
    }

    const roleSel = document.getElementById("regRole");
    const regBtn = document.getElementById("regBtn");
    if (roleSel && regBtn) {
      const engFields = document.getElementById("engExtraFields");
      const requestedRole = new URLSearchParams(window.location.search).get("role");
      if (requestedRole === "engineer") roleSel.value = "engineer";
      roleSel.addEventListener("change", () => {
        engFields.classList.toggle("hidden", roleSel.value !== "engineer");
      });
      roleSel.dispatchEvent(new Event("change"));

      regBtn.addEventListener("click", async () => {
        if (regBtn.disabled) return;
        const err = document.getElementById("regErr");
        err.classList.add("hidden");
        const role = roleSel.value;
        const form = new FormData();
        form.append("role", role);
        form.append("username", document.getElementById("regUser").value);
        form.append("full_name", document.getElementById("regName").value);
        form.append("password", document.getElementById("regPass").value);
        form.append("language", PD.state.lang);
        if (role === "engineer") {
          form.append("credential_note", document.getElementById("regCred").value);
          form.append("phone", document.getElementById("regPhone").value);
          const idFile = document.getElementById("regIdCard").files[0];
          if (!idFile) {
            err.textContent = PD.state.strings.err_id_card_required;
            err.classList.remove("hidden");
            return;
          }
          form.append("id_card", idFile);
        }
        const prevTxt = regBtn.textContent;
        regBtn.disabled = true;
        regBtn.textContent = PD.state.strings.msg_sending || "...";
        try {
          const resp = await fetch("/api/auth/register", {
            method: "POST",
            headers: { "X-Requested-With": "fetch" },
            body: form,
          });
          const data = await resp.json();
          if (!resp.ok) {
            err.textContent = PD.translateError(data.error_code);
            err.classList.remove("hidden");
            regBtn.disabled = false;
            regBtn.textContent = prevTxt;
            return;
          }
          try { sessionStorage.setItem("pd_user_cache", JSON.stringify(data.user)); } catch (e) {}
          if (data.user.role === "engineer") window.location.href = "/expert.html";
          else window.location.href = safeNext || "/cases.html";
        } catch (e) {
          err.textContent = PD.translateError("network");
          err.classList.remove("hidden");
          regBtn.disabled = false;
          regBtn.textContent = prevTxt;
        }
      });
    }
  });
})();
