/* What it does: Handles farmer/engineer registration, login, logout, and account deletion. */
(function () {
  function renderAuthState() {
    const user = PD.state.user;
    const signedCard = document.getElementById("signedInCard");
    const formsWrap = document.getElementById("authFormsWrap");
    const notice = document.getElementById("engineerStatusNotice");
    notice.classList.add("hidden");
    if (user) {
      signedCard.classList.remove("hidden");
      formsWrap.classList.add("hidden");
      const roleText = PD.state.strings["role_" + user.role] || user.role;
      document.getElementById("userSummary").textContent = user.username + " (" + roleText + ")";
      if (user.role === "engineer" && user.engineer_status === "pending") {
        notice.textContent = PD.state.strings.engineer_pending_msg;
        notice.classList.remove("hidden");
      } else if (user.role === "engineer" && user.engineer_status === "rejected") {
        notice.textContent = (PD.state.strings.engineer_rejected_msg || "Rejected") + ": " + (user.rejection_reason || "-");
        notice.classList.remove("hidden");
      }
    } else {
      signedCard.classList.add("hidden");
      formsWrap.classList.remove("hidden");
    }
  }

  document.addEventListener("DOMContentLoaded", async () => {
    await PD.initCommon(renderAuthState);
    renderAuthState();

    const roleSel = document.getElementById("regRole");
    const engFields = document.getElementById("engExtraFields");
    roleSel.addEventListener("change", () => {
      engFields.classList.toggle("hidden", roleSel.value !== "engineer");
    });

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
      const u = data.user;
      if (u.role === "admin") {
        window.location.href = "/admin.html";
      } else if (u.role === "engineer" && u.engineer_status === "approved") {
        window.location.href = "/expert.html";
      } else if (u.role === "engineer") {
        PD.state.user = u;
        renderAuthState();
      } else {
        window.location.href = "/cases.html";
      }
    });

    document.getElementById("regBtn").addEventListener("click", async () => {
      const err = document.getElementById("regErr");
      err.classList.add("hidden");
      const role = roleSel.value;
      const resp = await PD.postJson("/api/auth/register", {
        role: role,
        username: document.getElementById("regUser").value,
        full_name: document.getElementById("regName").value,
        credential_note: document.getElementById("regCred").value,
        phone: document.getElementById("regPhone").value,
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
      if (data.user.role === "engineer") {
        renderAuthState();
      } else {
        window.location.href = "/cases.html";
      }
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
