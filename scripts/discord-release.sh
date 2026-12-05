#!/usr/bin/env bash
# Posts a release to the addons' Discord server through a channel webhook.
#
#   scripts/discord-release.sh <title> <alpha|beta|release> <notes file> <link>
#
# DISCORD_WEBHOOK is the webhook of the channel to post in; without it the
# post is skipped. DISCORD_ROLE, if set, is the ID of a (mentionable) role to
# ping. DISCORD_COLOR is the embed's colour as a decimal number.
# DISCORD_USERNAME and DISCORD_AVATAR (a public image URL), if set, are the
# name and picture the post shows instead of the webhook's own.
# A Discord problem only prints a warning, so it never fails a release.
set -uo pipefail

title="${1:?usage: $0 <title> <type> <notes file> <link>}"
type="${2:?}"
notes_file="${3:?}"
link="${4:?}"

if [ -z "${DISCORD_WEBHOOK:-}" ]; then
    echo "Discord webhook not set, skipping."
    exit 0
fi

# Embeds show Markdown headings as plain "###" text, so make them bold.
# An embed's text stops at 4096 characters.
notes=$(sed -E 's/^#{1,6}[[:space:]]+(.*)$/**\1**/' "$notes_file")
if [ "${#notes}" -gt 3900 ]; then
    notes="${notes:0:3900}"$'\n…'
fi

if [ "$type" = "release" ]; then
    line="A new version is out."
else
    line="A new $type build is ready to test."
fi
content="$line"
if [ -n "${DISCORD_ROLE:-}" ]; then
    content="<@&$DISCORD_ROLE> $line"
fi

payload=$(jq -n --arg content "$content" --arg role "${DISCORD_ROLE:-}" --arg title "$title" \
    --arg url "$link" --arg desc "$notes" --argjson color "${DISCORD_COLOR:-5793266}" \
    --arg username "${DISCORD_USERNAME:-}" --arg avatar "${DISCORD_AVATAR:-}" '
    {content: $content,
     allowed_mentions: {parse: [], roles: (if $role == "" then [] else [$role] end)},
     embeds: [{title: $title, url: $url, description: $desc, color: $color}]}
    + (if $username == "" then {} else {username: $username} end)
    + (if $avatar == "" then {} else {avatar_url: $avatar} end)')

if curl -sS --fail-with-body -H "Content-Type: application/json" -d "$payload" "$DISCORD_WEBHOOK"; then
    echo "Posted to Discord."
else
    echo "::warning::Couldn't post the release to Discord."
fi
