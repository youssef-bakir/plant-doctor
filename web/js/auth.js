/* What it does: Handles separate login.html and register.html (with engineer ID card upload). */
(function () {
  document.addEventListener("DOMContentLoaded", async () => {
    await PD.initCommon();

    const loginBtn = document.getElementById("loginBtn");
    if (loginBtn) {
      loginBtn.addEventListener("click", async () => {
        const err = document.getElementById("loginErr");
        err.classList.add("hidden");
        const resp = await PD.postJson("/api/auth/login", {
          username: document.getElementById("loginUser").value,
          password: document.getElementById("loginPass").value,
        });
        const data = await resp.json();
        if (!resp.ok) {
          err.textContent = PD.translateError(data.error_code);
          err.classList.remove("hidden");
          return;
        }
        const u = data.user;
        if (u.role === "admin") window.location.href = "/admin.html";
        else if (u.role === "engineer") window.location.href = "/expert.html";
        else window.location.href = "/cases.html";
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
        const resp = await fetch("/api/auth/register", {
          method: "POST",
          headers: { "X-Requested-With": "fetch" },
          body: form,
        });
        const data = await resp.json();
        if (!resp.ok) {
          err.textContent = PD.translateError(data.error_code);
          err.classList.remove("hidden");
          return;
        }
        if (data.user.role === "engineer") window.location.href = "/expert.html";
        else window.location.href = "/cases.html";
      });
    }
  });
})();
