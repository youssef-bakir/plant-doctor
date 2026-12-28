/* What it does: Public contact form saving messages to /api/contact with 1-click mailto fallback. */
(function () {
  const OWNER_EMAIL = "youssebakir19@gmail.com";

  function buildMailtoUrl(name, email, subject, message) {
    const subj = subject || (PD.state.lang === "ar" ? "رسالة من منصة ثمار" : "Message from Thimar");
    const lines = [];
    if (name) lines.push((PD.state.lang === "ar" ? "الاسم: " : "Name: ") + name);
    if (email) lines.push((PD.state.lang === "ar" ? "البريد: " : "Email: ") + email);
    if (message) lines.push("", message);
    return (
      "mailto:" + OWNER_EMAIL +
      "?subject=" + encodeURIComponent(subj) +
      "&body=" + encodeURIComponent(lines.join("\n"))
    );
  }

  function showStatus(text, isError) {
    const el = document.getElementById("contactStatus");
    if (!el) return;
    el.textContent = text;
    el.classList.remove("hidden", "is-ok", "is-err");
    el.classList.add(isError ? "is-err" : "is-ok");
  }

  function bindContact() {
    const copyBtn = document.getElementById("copyEmailBtn");
    const form = document.getElementById("contactForm");
    const nameEl = document.getElementById("contactName");
    const emailEl = document.getElementById("contactEmail");
    const subjEl = document.getElementById("contactSubject");
    const msgEl = document.getElementById("contactMessage");
    const mailtoBtn = document.getElementById("contactMailtoFallback");
    const submitBtn = document.getElementById("contactSubmitBtn");
    if (!form) return;

    const syncMailto = () => {
      if (mailtoBtn) {
        mailtoBtn.href = buildMailtoUrl(
          nameEl.value.trim(),
          emailEl.value.trim(),
          subjEl.value.trim(),
          msgEl.value.trim()
        );
      }
    };
    [nameEl, emailEl, subjEl, msgEl].forEach((el) => el.addEventListener("input", syncMailto));
    syncMailto();

    if (copyBtn) {
      copyBtn.addEventListener("click", async () => {
        try {
          await navigator.clipboard.writeText(OWNER_EMAIL);
        } catch (e) {
          const tmp = document.createElement("textarea");
          tmp.value = OWNER_EMAIL;
          document.body.appendChild(tmp);
          tmp.select();
          document.execCommand("copy");
          tmp.remove();
        }
        PD.toast(PD.state.strings.contact_email_copied || "Email copied!");
      });
    }

    form.addEventListener("submit", async (e) => {
      e.preventDefault();
      const tr = PD.state.strings;
      const name = nameEl.value.trim();
      const email = emailEl.value.trim();
      const subject = subjEl.value.trim();
      const message = msgEl.value.trim();

      if (!name || !email || email.indexOf("@") < 1 || message.length < 5) {
        showStatus(tr.contact_err_fields || "Please fill name, valid email, and message.", true);
        return;
      }

      submitBtn.disabled = true;
      try {
        const res = await fetch("/api/contact", {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ name, email, subject, message }),
        });
        if (res.ok) {
          const data = await res.json().catch(() => ({}));
          if (data.emailed) {
            showStatus(tr.contact_sent_ok || "Email sent successfully!", false);
          } else {
            showStatus(
              PD.state.lang === "ar"
                ? "تم حفظ رسالتك في النظام بنجاح — لو عايز توصل مباشرة لإيميل المطوّر دلوقتي اضغط «فتح في تطبيق البريد»."
                : "Message saved! To deliver it straight to the developer's inbox right now, click 'Open in email app'.",
              false
            );
          }
          syncMailto();
        } else {
          showStatus(tr.contact_err_send || "Could not send right now. Use the email button.", true);
        }
      } catch (err) {
        showStatus(tr.contact_err_send || "Could not send right now. Use the email button.", true);
      } finally {
        submitBtn.disabled = false;
      }
    });
  }

  PD.initCommon(() => {}).then(bindContact);
})();
