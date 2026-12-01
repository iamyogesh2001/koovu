"""Point Koovu's Supabase auth emails at Resend and install the sign-in code email.

    RESEND_API_KEY=re_... python3 supabase/email_setup.py --sender hello@yourdomain.com

Leave RESEND_API_KEY unset if Resend's Supabase integration already filled in
the SMTP settings; the script then only installs the templates.

Needs a Supabase access token: SUPABASE_ACCESS_TOKEN, or the one `supabase login`
saved in the macOS keychain.
"""

import argparse
import json
import os
import subprocess
import sys
import urllib.error
import urllib.request

PROJECT = "kvvdscjpyvodmnuuqwul"
CONFIG_URL = f"https://api.supabase.com/v1/projects/{PROJECT}/config/auth"
LOGO_URL = f"https://{PROJECT}.supabase.co/storage/v1/object/public/brand/koovu-logo.png"
CODE_MINUTES = 15


def access_token():
    token = os.environ.get("SUPABASE_ACCESS_TOKEN")
    if token:
        return token
    try:
        return subprocess.check_output(
            ["security", "find-generic-password", "-s", "Supabase CLI", "-a", "supabase", "-w"],
            text=True, stderr=subprocess.DEVNULL).strip()
    except subprocess.CalledProcessError:
        sys.exit("No Supabase token. Run `supabase login` or set SUPABASE_ACCESS_TOKEN.")


def code_email(line):
    """Go template rendered by Supabase: .Token is the code, .Data is the user's metadata."""
    return f"""<div style="background:#f4f4f5;padding:40px 16px;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif;">
  <div style="max-width:460px;margin:0 auto;background:#ffffff;border-radius:20px;padding:40px 36px;">
    <table role="presentation" cellpadding="0" cellspacing="0" border="0" style="margin-bottom:32px;"><tr>
      <td style="vertical-align:middle;"><img src="{LOGO_URL}" width="40" height="40" alt="Koovu" style="display:block;border:0;border-radius:9px;"></td>
      <td style="padding-left:12px;vertical-align:middle;font-size:20px;font-weight:600;letter-spacing:-0.3px;color:#0a0a0a;">Koovu</td>
    </tr></table>
    <p style="margin:0 0 12px;font-size:16px;font-weight:600;color:#0a0a0a;">Hi{{{{ if .Data.first_name }}}} {{{{ .Data.first_name }}}}{{{{ end }}}},</p>
    <p style="margin:0 0 24px;font-size:15px;line-height:1.55;color:#52525b;">{line}</p>
    <div style="font-family:'SF Mono',Menlo,Consolas,monospace;font-size:36px;font-weight:600;letter-spacing:10px;color:#0a0a0a;background:#f4f4f5;border-radius:14px;padding:20px 0 20px 10px;text-align:center;">{{{{ .Token }}}}</div>
    <p style="margin:16px 0 0;font-size:13px;color:#71717a;text-align:center;">This one-time password expires in {CODE_MINUTES} minutes.</p>
    <div style="border-top:1px solid #e4e4e7;margin:32px 0 20px;"></div>
    <p style="margin:0;font-size:12.5px;line-height:1.55;color:#a1a1aa;">Didn't ask for this? You can safely ignore this email. Nobody can sign in without this password.</p>
  </div>
  <p style="margin:20px 0 0;text-align:center;font-size:12px;color:#a1a1aa;">Koovu &middot; Voice typing for iPhone and Mac</p>
</div>"""


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--sender", help="From address on your verified Resend domain")
    parser.add_argument("--name", default="Koovu", help="From name")
    parser.add_argument("--per-hour", type=int, default=30, help="Supabase cap on auth emails per hour")
    args = parser.parse_args()

    body = {
        "mailer_otp_length": 6,
        "mailer_otp_exp": CODE_MINUTES * 60,
        "mailer_subjects_magic_link": "{{ .Token }} is your Koovu one-time password",
        "mailer_templates_magic_link_content": code_email(
            "To log in to Koovu, enter this one-time password in the app."),
        "mailer_subjects_confirmation": "{{ .Token }} is your Koovu one-time password",
        "mailer_templates_confirmation_content": code_email(
            "Welcome to Koovu! To log in for the first time, enter this one-time password in the app."),
    }
    resend_key = os.environ.get("RESEND_API_KEY", "").strip()
    if resend_key:
        if not args.sender:
            sys.exit("--sender is required with RESEND_API_KEY (an address on your verified Resend domain).")
        body.update({
            "smtp_host": "smtp.resend.com",
            "smtp_port": "465",
            "smtp_user": "resend",
            "smtp_pass": resend_key,
            "smtp_admin_email": args.sender,
            "smtp_sender_name": args.name,
            "rate_limit_email_sent": args.per_hour,
        })

    request = urllib.request.Request(
        CONFIG_URL, data=json.dumps(body).encode(), method="PATCH",
        headers={"Authorization": f"Bearer {access_token()}",
                 "Content-Type": "application/json", "User-Agent": "koovu-email-setup"})
    try:
        config = json.loads(urllib.request.urlopen(request, timeout=30).read())
    except urllib.error.HTTPError as error:
        sys.exit(f"Supabase said {error.code}: {error.read().decode()[:400]}")

    print("SMTP:", config.get("smtp_host") or "Supabase default (templates need custom SMTP)",
          "as", config.get("smtp_admin_email"))
    print("Code:", config.get("mailer_otp_length"), "digits, expires in",
          config.get("mailer_otp_exp"), "seconds")
    print("Emails per hour:", config.get("rate_limit_email_sent"))
    print("Templates installed:", "{{ .Token }}" in (config.get("mailer_templates_magic_link_content") or ""))


if __name__ == "__main__":
    main()
