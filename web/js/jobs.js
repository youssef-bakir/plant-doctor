/* What it does: Agricultural labor jobs board with public filters and owner/admin controls. */
(function () {
  let jobs = [];

  function fillFilterGov(sel) {
    const tr = PD.state.strings;
    sel.textContent = "";
    const allOpt = document.createElement("option");
    allOpt.value = "";
    allOpt.textContent = tr.filter_all || "All";
    sel.appendChild(allOpt);
    if (window.PDWeather) {
      PDWeather.GOVS.forEach((g) => {
        const opt = document.createElement("option");
        opt.value = g;
        opt.textContent = PDWeather.govLabel(g);
        sel.appendChild(opt);
      });
    }
  }

  function renderJobs() {
    const tr = PD.state.strings;
    const host = document.getElementById("jobsList");
    const empty = document.getElementById("jobsEmpty");
    const q = String((document.getElementById("jbSearch") || {}).value || "").trim().toLowerCase();
    const visible = jobs.filter((j) => !q || String(j.title || "").toLowerCase().includes(q) || String(j.notes || "").toLowerCase().includes(q));
    const openCount = visible.filter((j) => j.status === "open").length;
    const cb = document.getElementById("jobsCountBadge");
    if (cb) cb.textContent = (tr.jobs_open_count || "Open jobs") + ": " + openCount;
    host.textContent = "";
    empty.classList.toggle("hidden", visible.length > 0);
    const u = PD.state.user;
    visible.forEach((j) => {
      const card = document.createElement("article");
      card.className = "request-card " + (j.status === "open" ? "accent-open" : "accent-closed");
      const head = document.createElement("div");
      head.className = "request-card-head";
      const title = document.createElement("strong");
      title.textContent = j.title;
      const badge = document.createElement("span");
      badge.className = "badge " + (j.status === "open" ? "badge-accent" : "");
      badge.textContent = tr["job_status_" + j.status] || j.status;
      head.append(title, badge);
      const badges = document.createElement("div");
      badges.className = "badge-list";
      const bType = document.createElement("span");
      bType.className = "chip";
      bType.textContent = tr["jt_" + j.job_type] || j.job_type;
      const bGov = document.createElement("span");
      bGov.className = "chip";
      bGov.textContent = tr["gov_" + j.governorate] || j.governorate;
      const bNum = document.createElement("span");
      bNum.className = "chip";
      bNum.textContent = (tr.jobs_field_workers || "Workers") + ": " + j.workers_needed;
      badges.append(bType, bGov, bNum);
      const meta = document.createElement("div");
      meta.className = "card-kv-list";
      if (j.daily_wage) {
        const rw = document.createElement("div");
        rw.className = "card-kv-row";
        const kw = document.createElement("span"); kw.className = "card-kv-key"; kw.textContent = tr.lbl_wage || "Daily wage";
        const vw = document.createElement("span"); vw.className = "card-kv-val"; vw.textContent = j.daily_wage;
        rw.append(kw, vw); meta.appendChild(rw);
      }
      const rd = document.createElement("div");
      rd.className = "card-kv-row";
      const kd = document.createElement("span"); kd.className = "card-kv-key"; kd.textContent = tr.lbl_posted_on || "Posted on";
      const vd = document.createElement("span"); vd.className = "card-kv-val"; vd.textContent = String(j.created_at || "").slice(0, 10);
      rd.append(kd, vd); meta.appendChild(rd);
      card.append(head, badges, meta);
      if (j.notes) {
        const n = document.createElement("div");
        n.textContent = j.notes;
        card.appendChild(n);
      }
      if (j.contact_phone) card.appendChild(PD.makeContactBar(j.contact_phone));
      if (u && (u.role === "admin" || u.id === j.user_id)) {
        const actions = document.createElement("div");
        actions.className = "card-actions-bar";
        const togBtn = document.createElement("button");
        togBtn.type = "button";
        togBtn.className = "btn btn-secondary";
        const nextSt = j.status === "open" ? "closed" : "open";
        togBtn.textContent = nextSt === "closed" ? (tr.jobs_close || "Close") : (tr.jobs_reopen || "Reopen");
        togBtn.addEventListener("click", async () => {
          await PD.postJson("/api/jobs/" + j.id + "/status", { status: nextSt });
          loadJobs();
        });
        const delBtn = document.createElement("button");
        delBtn.type = "button";
        delBtn.className = "btn btn-warn";
        delBtn.textContent = tr.btn_delete || "Delete";
        delBtn.addEventListener("click", async () => {
          if (!window.confirm(tr.confirm_delete_item || "Delete this item?")) return;
          await PD.postJson("/api/jobs/" + j.id, null, "DELETE");
          loadJobs();
        });
        actions.append(togBtn, delBtn);
        card.appendChild(actions);
      }
      host.appendChild(card);
    });
  }

  async function loadJobs() {
    const gov = document.getElementById("jbFilterGov").value || "";
    const jt = document.getElementById("jbFilterType").value || "";
    const p = new URLSearchParams();
    if (gov) p.set("gov", gov);
    if (jt) p.set("job_type", jt);
    const resp = await fetch("/api/jobs?" + p.toString());
    if (resp.ok) {
      jobs = (await resp.json()).jobs || [];
      renderJobs();
    }
  }

  PD.onReady(async () => {
    await PD.initCommon(() => {
      fillFilterGov(document.getElementById("jbFilterGov"));
      if (window.PDWeather) PDWeather.fillGovSelect(document.getElementById("jbGov"), document.getElementById("jbGov").value || "cairo");
      renderJobs();
    });
    fillFilterGov(document.getElementById("jbFilterGov"));
    if (window.PDWeather) PDWeather.fillGovSelect(document.getElementById("jbGov"), (PD.state.user && PD.state.user.governorate) || "cairo");
    await loadJobs();

    document.getElementById("jbFilterGov").addEventListener("change", loadJobs);
    document.getElementById("jbFilterType").addEventListener("change", loadJobs);
    const jbSearch = document.getElementById("jbSearch");
    if (jbSearch) jbSearch.addEventListener("input", renderJobs);
    document.getElementById("toggleJobFormBtn").addEventListener("click", () => {
      if (!PD.state.user) {
        window.location.href = "/login.html?next=/jobs.html";
        return;
      }
      const pEl = document.getElementById("jbPhone");
      if (pEl && !pEl.value && PD.state.user.phone) pEl.value = PD.state.user.phone;
      document.getElementById("jobFormCard").classList.toggle("hidden");
    });
    document.getElementById("jbSaveBtn").addEventListener("click", async () => {
      const tr = PD.state.strings;
      const err = document.getElementById("jbErr");
      const ok = PD.validateFields([
        { id: "jbTitle", label: tr.jobs_field_title || "Title" },
        { id: "jbPhone", label: tr.contact_phone_required || "Phone", test: (v) => v.replace(/[^\d]/g, "").length >= 7 },
      ], err);
      if (!ok) return;
      const resp = await PD.postJson("/api/jobs", {
        title: document.getElementById("jbTitle").value,
        governorate: document.getElementById("jbGov").value,
        job_type: document.getElementById("jbType").value,
        workers_needed: document.getElementById("jbWorkers").value,
        daily_wage: document.getElementById("jbWage").value,
        contact_phone: document.getElementById("jbPhone").value,
        notes: document.getElementById("jbNotes").value,
      });
      if (!resp.ok) {
        err.textContent = PD.translateError((await resp.json().catch(() => ({}))).error_code);
        err.classList.remove("hidden");
        return;
      }
      document.getElementById("jobFormCard").reset();
      document.getElementById("jobFormCard").classList.add("hidden");
      PD.showToast(PD.state.strings.jobs_posted || "Posted");
      await loadJobs();
    });
  });
})();
