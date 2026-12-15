/* What it does: Admin engineer approvals via dialog, searchable user table, counts, and audit log. */
(function () {
  let dashboardData = null;
  let pendingAction = null;

  function openDecisionModal(titleText, confirmText, isWarn, onConfirm) {
    document.getElementById("adminModalTitle").textContent = titleText;
    const cBtn = document.getElementById("adminModalConfirm");
    cBtn.textContent = confirmText;
    cBtn.className = isWarn ? "btn btn-warn" : "btn btn-primary";
    document.getElementById("adminReasonInput").value = "";
    pendingAction = onConfirm;
    document.getElementById("adminModal").classList.remove("hidden");
  }

  function renderUsersTable() {
    if (!dashboardData) return;
    const q = (document.getElementById("userSearch").value || "").trim().toLowerCase();
    const uBody = document.getElementById("usersBody");
    uBody.textContent = "";
    (dashboardData.users || [])
      .filter((u) => !q || u.username.toLowerCase().includes(q) || u.role.toLowerCase().includes(q))
      .forEach((u) => {
        const tr = document.createElement("tr");
        const td1 = document.createElement("td");
        const roleName = PD.state.strings["role_" + u.role] || u.role;
        const engineerState = u.engineer_status !== "none" ? ": " + (PD.state.strings["engineer_status_" + u.engineer_status] || u.engineer_status) : "";
        td1.textContent = u.username + " (" + roleName + engineerState + ")";
        const td2 = document.createElement("td");
        td2.textContent = PD.state.strings[u.is_active ? "account_status_active" : "account_status_disabled"];
        const td3 = document.createElement("td");
        if (u.id !== PD.state.user.id) {
          const b = document.createElement("button");
          b.className = "btn btn-secondary";
          b.textContent = u.is_active ? PD.state.strings.btn_deactivate : PD.state.strings.btn_reactivate;
          b.addEventListener("click", () => {
            const ep = u.is_active ? "deactivate" : "reactivate";
            openDecisionModal(b.textContent + ": " + u.username, b.textContent, Boolean(u.is_active), async (reason) => {
              await PD.postJson("/api/admin/users/" + u.id + "/" + ep, { reason: reason });
              loadDashboard();
            });
          });
          td3.appendChild(b);
        }
        tr.appendChild(td1);
        tr.appendChild(td2);
        tr.appendChild(td3);
        uBody.appendChild(tr);
      });
  }

  async function loadDashboard() {
    const resp = await fetch("/api/admin/dashboard");
    if (!resp.ok) return;
    dashboardData = await resp.json();

    const cGrid = document.getElementById("adminCounts");
    cGrid.textContent = "";
    Object.entries(dashboardData.counts || {}).forEach(([k, v]) => {
      const box = document.createElement("div");
      box.className = "stat-card";
      const val = document.createElement("strong");
      val.textContent = String(v);
      const lbl = document.createElement("span");
      lbl.textContent = PD.state.strings["cnt_" + k] || k.replace(/_/g, " ");
      box.appendChild(val);
      box.appendChild(lbl);
      cGrid.appendChild(box);
    });

    const pList = document.getElementById("pendingList");
    pList.textContent = "";
    (dashboardData.pending_engineers || []).forEach((u) => {
      const card = document.createElement("div");
      card.className = "case-item";
      const title = document.createElement("strong");
      title.textContent = u.username + " — " + (u.full_name || "");
      const info = document.createElement("div");
      info.className = "muted";
      info.textContent = (u.credential_note || "") + (u.phone ? " · " + u.phone : "");
      card.appendChild(title);
      card.appendChild(info);
      if (u.id_card_file) {
        const idImg = document.createElement("img");
        idImg.src = "/api/admin/engineers/" + u.id + "/id-card";
        idImg.alt = PD.state.strings.admin_id_card || "ID card";
        idImg.className = "zoomable-img";
        idImg.style.maxInlineSize = "220px";
        idImg.style.maxBlockSize = "140px";
        idImg.style.borderRadius = "8px";
        idImg.style.marginBlock = "0.5rem";
        idImg.style.display = "block";
        idImg.addEventListener("click", () => PD.openLightbox(idImg.src, u.username + " — " + idImg.alt));
        card.appendChild(idImg);
      }
      const btns = document.createElement("div");
      btns.className = "chips";
      const okBtn = document.createElement("button");
      okBtn.className = "btn btn-primary";
      okBtn.textContent = PD.state.strings.btn_approve;
      okBtn.addEventListener("click", () => {
        openDecisionModal(PD.state.strings.btn_approve + ": " + u.username, PD.state.strings.btn_approve, false, async (reason) => {
          await PD.postJson("/api/admin/engineers/" + u.id + "/approve", { reason: reason });
          loadDashboard();
        });
      });
      const noBtn = document.createElement("button");
      noBtn.className = "btn btn-warn";
      noBtn.textContent = PD.state.strings.btn_reject;
      noBtn.addEventListener("click", () => {
        openDecisionModal(PD.state.strings.btn_reject + ": " + u.username, PD.state.strings.btn_reject, true, async (reason) => {
          await PD.postJson("/api/admin/engineers/" + u.id + "/reject", { reason: reason });
          loadDashboard();
        });
      });
      btns.appendChild(okBtn);
      btns.appendChild(noBtn);
      card.appendChild(btns);
      pList.appendChild(card);
    });

    renderUsersTable();

    const aBody = document.getElementById("auditBody");
    aBody.textContent = "";
    (dashboardData.audit_logs || []).forEach((a) => {
      const tr = document.createElement("tr");
      const td1 = document.createElement("td");
      const action = PD.state.strings["admin_audit_" + a.action] || PD.state.strings.admin_audit_action;
      td1.textContent = String(a.created_at).slice(0, 16).replace("T", " ") + " | " + a.admin_username + " → " + action + " → " + a.target_username;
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
    document.getElementById("userSearch").addEventListener("input", renderUsersTable);
    document.getElementById("adminModalCancel").addEventListener("click", () => {
      document.getElementById("adminModal").classList.add("hidden");
    });
    document.getElementById("adminModalConfirm").addEventListener("click", async () => {
      const reason = document.getElementById("adminReasonInput").value || "";
      document.getElementById("adminModal").classList.add("hidden");
      if (pendingAction) await pendingAction(reason);
    });
    await loadDashboard();
  });
})();
