#!/usr/bin/env python3
"""
Google Tasks for the lock screen.
Outputs incomplete tasks (first tasklist), one per line.

First-time setup:
  1. pip install --user google-auth-oauthlib google-api-python-client
  2. Go to https://console.cloud.google.com → Enable Google Tasks API
     (same project / credentials as Calendar — just enable the extra API)
  3. Run: python3 ~/.config/scripts/google-tasks.py
     (opens browser → saves token to ~/.config/google-token-tasks.json)
"""
import sys, os

CREDS_FILE = os.path.expanduser("~/.config/google-credentials.json")
TOKEN_FILE  = os.path.expanduser("~/.config/google-token-tasks.json")
SCOPES      = ["https://www.googleapis.com/auth/tasks.readonly"]

def main():
    try:
        from google.oauth2.credentials import Credentials
        from google.auth.transport.requests import Request
        from google_auth_oauthlib.flow import InstalledAppFlow
        from googleapiclient.discovery import build
    except ImportError:
        sys.exit(0)

    if not os.path.exists(CREDS_FILE):
        sys.exit(0)

    creds = None
    if os.path.exists(TOKEN_FILE):
        creds = Credentials.from_authorized_user_file(TOKEN_FILE, SCOPES)

    if not creds or not creds.valid:
        if creds and creds.expired and creds.refresh_token:
            creds.refresh(Request())
        else:
            flow = InstalledAppFlow.from_client_secrets_file(CREDS_FILE, SCOPES)
            creds = flow.run_local_server(port=0)
        with open(TOKEN_FILE, "w") as f:
            f.write(creds.to_json())

    service   = build("tasks", "v1", credentials=creds)
    tasklists = service.tasklists().list(maxResults=5).execute()

    printed = 0
    for tl in tasklists.get("items", []):
        tasks = service.tasks().list(
            tasklist=tl["id"], showCompleted=False, maxResults=10
        ).execute()
        for t in tasks.get("items", []):
            if t.get("status") == "completed":
                continue
            title = t.get("title", "").strip()
            if title:
                print(title)
                printed += 1
                if printed >= 6:
                    return

if __name__ == "__main__":
    main()
