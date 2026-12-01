/* What it does: Handles farmer registration, login, logout, and account deletion. */
(function () {
  function renderAuthState() {
    const user = PD.state.user;
    const signedCard = document.getElementById("signedInCard");
    const formsWrap = document.getElementById("authFormsWrap");
    if (user) {
      signedCard.classList.remove("hidden");
      formsWrap.classList.add("hidden");
      const roleText = PD.state.strings["role_" + user.role] || user.role;
      document.getElementById("userSummary").textContent = user.username + " (" + roleText + ")";
    } else {
      signedCard.classList.add("hidden");
      formsWrap.classList.remove("hidden");
    }
  }

  document.addEventListener("DOMContentLoaded", async () => {
    await PD.initCommon(renderAuthState);
    renderAuthState();

    document.getElementById("loginBtn").addEventListener("click", async () => {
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
      PD.state.user = data.user;
      window.location.href = data.user.role === "engineer" ? "/expert.html" : "/cases.html";
    });

    document.getElementById("regBtn").addEventListener("click", async () => {
      const err = document.getElementById("regErr");
      err.classList.add("hidden");
      const resp = await PD.postJson("/api/auth/register", {
        username: document.getElementById("regUser").value,
        full_name: document.getElementById("regName").value,
        password: document.getElementById("regPass").value,
        language: PD.state.lang,
      });
      const data = await resp.json();
      if (!resp.ok) {
        err.textContent = PD.translateError(data.error_code);
        err.classList.remove("hidden");
        return;
      }
      PD.state.user = data.user;
      window.location.href = "/cases.html";
    });

    document.getElementById("logoutBtn").addEventListener("click", async () => {
      await PD.postJson("/api/auth/logout", {});
      PD.state.user = null;
      renderAuthState();
    });

    document.getElementById("deleteAccBtn").addEventListener("click", async () => {
      const msg = PD.state.strings.confirm_delete_account || "Delete account?";
      if (!window.confirm(msg)) return;
      const resp = await PD.postJson("/api/auth/me", null, "DELETE");
      if (resp.ok) {
        PD.state.user = null;
        renderAuthState();
      }
    });
  });
})();
