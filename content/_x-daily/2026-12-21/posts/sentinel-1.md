---
kind: x-daily
date: "2026-12-21"
source: "sentinel"
channel: x
angle: "The token you never gave the model"
generated_at: "2026-12-21T05:43:22.057Z"
model: "MiniMax-M3.1-Flash"
char_count: 275
---

An audit tool that can push code is not an audit tool.

Sentinel (alpha) builds the model env from an allowlist: no GH_TOKEN, no GITHUB_TOKEN, no Actions OIDC or cache token. The model never holds the write credential.

A separate process files the issues, holding the token.
