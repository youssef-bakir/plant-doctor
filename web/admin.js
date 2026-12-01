/* What it does: Admin dashboard for approving/rejecting engineers, user status, and audit logs. */
(function () {
  function getReason() {
    return document.getElementById("adminReason").value || "";
  }

  async function loadDashboard() {
    const resp = await fetch("/api/admin/dashboard");
    if (!resp.ok) return;
    const d = await resp.json();

    const cGrid = document.getElementById("adminCounts");
    cGrid.textContent = "";
    Object.entries(d.counts || {}).forEach(([k, v]) => {
      const box = document.createElement("div");
      box.className = "stat-card";
      const val = document.createElement("strong");
      val.textContent = String(v);
      const lbl = document.createElement("span");
      lbl.textContent = k.replace(/_/g, " ");
      box.appendChild(val);
      box.appendChild(lbl);
      cGrid.appendChild(box);
    });

    const pList = document.getElementById("pendingList");
    pList.textContent = "";
    (d.pending_engineers || []).forEach((u) => {
      const card = document.createElement("div");
      card.className = "case-item";
      const title = document.createElement("strong");
      title.textContent = u.username + " — " + (u.full_name || "");
      const info = document.createElement("div");
      info.className = "muted";
      info.textContent = (u.credential_note || "") + (u.phone ? " | " + u.phone : "");
      const btns = document.createElement("div");
      btns.className = "chips";
      const okBtn = document.createElement("button");
      okBtn.className = "btn btn-primary";
      okBtn.textContent = PD.state.strings.btn_approve || "Approve";
      okBtn.addEventListener("click", async () => {
        await PD.postJson("/api/admin/engineers/" + u.id + "/approve", { reason: getReason() });
        loadDashboard();
      });
      const noBtn = document.createElement("button");
      noBtn.className = "btn btn-danger";
      noBtn.textContent = PD.state.strings.btn_reject || "Reject";
      noBtn.addEventListener("click", async () => {
        await PD.postJson("/api/admin/engineers/" + u.id + "/reject", { reason: getReason() });
        loadDashboard();
      });
      btns.appendChild(okBtn);
      btns.appendChild(noBtn);
      card.appendChild(title);
      card.appendChild(info);
      card.appendChild(btns);
      pList.appendChild(card);
    });

    const uBody = document.getElementById("usersBody");
    uBody.textContent = "";
    (d.users || []).forEach((u) => {
      const tr = document.createElement("tr");
      const td1 = document.createElement("td");
      td1.textContent = u.username + " (" + u.role + (u.engineer_status !== "none" ? ":" + u.engineer_status : "") + ")";
      const td2 = document.createElement("td");
      td2.textContent = u.is_active ? "active" : "disabled";
      const td3 = document.createElement("td");
      if (u.id !== PD.state.user.id) {
        const b = document.createElement("button");
        b.className = "btn btn-secondary";
        b.textContent = u.is_active ? (PD.state.strings.btn_deactivate || "Deactivate") : (PD.state.strings.btn_reactivate || "Reactivate");
        b.addEventListener("click", async () => {
          const ep = u.is_active ? "deactivate" : "reactivate";
          await PD.postJson("/api/admin/users/" + u.id + "/" + ep, { reason: getReason() });
          loadDashboard();
        });
        td3.appendChild(b);
      }
      tr.appendChild(td1);
      tr.appendChild(td2);
      tr.appendChild(td3);
      uBody.appendChild(tr);
    });

    const aBody = document.getElementById("auditBody");
    aBody.textContent = "";
    (d.audit_logs || []).forEach((a) => {
      const tr = document.createElement("tr");
      const td1 = document.createElement("td");
      td1.textContent = a.created_at + " | " + a.admin_username + " -> " + a.action + " -> " + a.target_username;
      const td2 = document.createElement("td");
      td2.textContent = a.reason || "-";
      tr.appendChild(td1);
      tr.appendChild(td2);
      aBody.appendChild(tr);
    });
  }

  document.addEventListener("DOMContentLoaded", async () => {
    await PD.initCommon(loadDashboard);
    if (!PD.state.user || PD.state.user.role !== "admin") {
      document.getElementById("adminDenied").classList.remove("hidden");
      return;
    }
    document.getElementById("adminContent").classList.remove("hidden");
    await loadDashboard();
  });
})();
