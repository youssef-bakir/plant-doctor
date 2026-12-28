/* What it does: Profile page avatar upload, name/phone update, password change, and account deletion. */
(function () {
  function syncProfileUi() {
    const u = PD.state.user;
    if (!u) return;
    const roleBadge = document.getElementById("profRoleBadge");
    if (roleBadge) {
      const rName = PD.state.strings["role_" + u.role] || u.role;
      const engSt = u.role === "engineer" && u.engineer_status && u.engineer_status !== "none"
        ? " — " + (PD.state.strings["engineer_status_" + u.engineer_status] || u.engineer_status)
        : "";
      roleBadge.textContent = rName + engSt;
      roleBadge.classList.remove("hidden");
    }
    const msEl = document.getElementById("profMemberSince");
    if (msEl && u.created_at) {
      msEl.textContent = (PD.state.strings.profile_member_since || "Joined") + ": " + String(u.created_at).slice(0, 10);
    }
    document.getElementById("profName").value = u.full_name || "";
    document.getElementById("profPhone").value = u.phone || "";
    const govSel = document.getElementById("profGov");
    if (govSel && window.PDWeather) {
      PDWeather.fillGovSelect(govSel, u.governorate || "cairo");
    }
    const specField = document.getElementById("profSpecialtyField");
    const specSel = document.getElementById("profSpecialty");
    const bioField = document.getElementById("profBioField");
    const ratingBox = document.getElementById("profRatingBox");
    if (u.role === "engineer") {
      if (specField) specField.classList.remove("hidden");
      if (specSel) specSel.value = u.specialty || "";
      bioField.classList.remove("hidden");
      document.getElementById("profBio").value = u.bio || "";
      ratingBox.classList.remove("hidden");
      ratingBox.textContent = u.rating_count
        ? (PD.state.strings.rating_summary_prefix + ": ★ " + u.avg_rating + " (" + u.rating_count + ")")
        : PD.state.strings.rating_none;
    } else {
      if (specField) specField.classList.add("hidden");
      bioField.classList.add("hidden");
      ratingBox.classList.add("hidden");
    }
    if (u.avatar_file) {
      PDFilePicker.setAvatar("/api/auth/avatar/" + encodeURIComponent(u.avatar_file));
    }
    const notice = document.getElementById("profileEngNotice");
    if (u.role === "engineer" && u.engineer_status === "pending") {
      notice.textContent = PD.state.strings.engineer_pending_msg;
      notice.classList.remove("hidden");
    } else if (u.role === "engineer" && u.engineer_status === "rejected") {
      notice.textContent = PD.state.strings.engineer_rejected_msg + ": " + (u.rejection_reason || "-");
      notice.classList.remove("hidden");
    }
  }

  PD.onReady(async () => {
    await PD.initCommon(syncProfileUi);
    if (!PD.state.user) return;
    syncProfileUi();

    document.getElementById("avatarInput").addEventListener("change", async (e) => {
      const f = e.target.files[0];
      if (!f) return;
      const form = new FormData();
      form.append("file", f);
      const resp = await fetch("/api/auth/avatar", { method: "POST", headers: { "X-Requested-With": "fetch" }, body: form });
      if (resp.ok) {
        PD.state.user = (await resp.json()).user;
        try { sessionStorage.setItem("pd_user_cache", JSON.stringify(PD.state.user)); } catch (e) {}
        syncProfileUi();
        PD.showToast(PD.state.strings.profile_saved);
      }
    });

    document.getElementById("saveProfBtn").addEventListener("click", async () => {
      const payload = {
        full_name: document.getElementById("profName").value,
        phone: document.getElementById("profPhone").value,
        governorate: (document.getElementById("profGov") || {}).value || "",
      };
      if (PD.state.user && PD.state.user.role === "engineer") {
        payload.bio = document.getElementById("profBio").value;
        payload.specialty = (document.getElementById("profSpecialty") || {}).value || "";
      }
      const resp = await PD.postJson("/api/auth/profile", payload);
      if (resp.ok) {
        PD.state.user = (await resp.json()).user;
        try { sessionStorage.setItem("pd_user_cache", JSON.stringify(PD.state.user)); } catch (e) {}
        PD.showToast(PD.state.strings.profile_saved);
      }
    });

    document.getElementById("savePwBtn").addEventListener("click", async () => {
      const err = document.getElementById("pwErr");
      err.classList.add("hidden");
      const resp = await PD.postJson("/api/auth/password", {
        old_password: document.getElementById("oldPw").value,
        new_password: document.getElementById("newPw").value,
      });
      if (!resp.ok) {
        err.textContent = PD.translateError((await resp.json()).error_code);
        err.classList.remove("hidden");
        return;
      }
      document.getElementById("oldPw").value = "";
      document.getElementById("newPw").value = "";
      PD.showToast(PD.state.strings.profile_saved);
    });

    document.getElementById("deleteAccBtn").addEventListener("click", async () => {
      if (!window.confirm(PD.state.strings.confirm_delete_account || "Delete account?")) return;
      const resp = await PD.postJson("/api/auth/me", null, "DELETE");
      if (resp.ok) window.location.href = "/";
    });
  });
})();
