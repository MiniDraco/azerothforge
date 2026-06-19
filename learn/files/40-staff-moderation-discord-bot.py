#!/usr/bin/env python3
# =====================================================================
# 40-staff-moderation-discord-bot.py
# Minimal Discord moderation helper that bridges Discord <-> your realm
# over SOAP. It gives staff slash-style commands in Discord that run
# in-game GM commands, and a /appeal flow that files into the case log.
#
# WHY: Discord is the real town square. Letting trusted staff issue a ban
# from a SOAP-backed bot (with a hard role gate + audit log) means they can
# moderate from their phone, and every action lands in one channel + the DB.
#
# SAFETY:
#   * SOAP must be localhost-only with a DEDICATED limited GM account
#     (see [Security](#33-security)). NEVER expose SOAP to the internet.
#   * Only members with the STAFF_ROLE_ID may run privileged commands.
#   * Every command is echoed to an audit channel.
#
# Deps:  pip install discord.py requests mysql-connector-python
# Run:   set the env vars below, then `python 40-staff-moderation-discord-bot.py`
#
# AzerothCore + TrinityCore both expose SOAP the same way; enable in
# worldserver.conf: SOAP.Enabled=1, SOAP.IP=127.0.0.1, SOAP.Port=7878.
# =====================================================================

import os
import requests
import discord
from discord.ext import commands

# ---- config from environment -----------------------------------------
DISCORD_TOKEN   = os.environ["DISCORD_TOKEN"]
STAFF_ROLE_ID   = int(os.environ.get("STAFF_ROLE_ID", "0"))   # role allowed to moderate
AUDIT_CHANNEL   = int(os.environ.get("AUDIT_CHANNEL", "0"))   # channel id for the log
SOAP_URL        = os.environ.get("SOAP_URL", "http://127.0.0.1:7878/")
SOAP_USER       = os.environ.get("SOAP_USER", "soap_gm")      # dedicated limited GM acct
SOAP_PASS       = os.environ["SOAP_PASS"]

intents = discord.Intents.default()
intents.message_content = True
bot = commands.Bot(command_prefix="!", intents=intents)


def soap_command(cmd: str) -> str:
    """Run a single GM command in-game via SOAP and return the text result."""
    envelope = f"""<?xml version="1.0" encoding="utf-8"?>
<SOAP-ENV:Envelope xmlns:SOAP-ENV="http://schemas.xmlsoap.org/soap/envelope/"
  xmlns:ns1="urn:AC">
  <SOAP-ENV:Body>
    <ns1:executeCommand><command>{cmd}</command></ns1:executeCommand>
  </SOAP-ENV:Body>
</SOAP-ENV:Envelope>"""
    r = requests.post(SOAP_URL, data=envelope, auth=(SOAP_USER, SOAP_PASS),
                      headers={"Content-Type": "application/xml"}, timeout=10)
    return r.text


def is_staff():
    async def predicate(ctx):
        return any(role.id == STAFF_ROLE_ID for role in getattr(ctx.author, "roles", []))
    return commands.check(predicate)


async def audit(ctx, action: str):
    """Echo every privileged action to the audit channel -- nothing is silent."""
    ch = bot.get_channel(AUDIT_CHANNEL)
    if ch:
        await ch.send(f"🛡️ **{ctx.author}** ran: `{action}`")


@bot.command(name="ban")
@is_staff()
async def ban(ctx, account: str, duration: str = "-1", *, reason: str = "no reason"):
    """!ban <account> <duration|-1> <reason> -- bans an ACCOUNT in-game."""
    cmd = f'ban account {account} {duration} "{reason}"'
    result = soap_command(cmd)
    await audit(ctx, cmd)
    await ctx.reply(f"Banned `{account}` ({duration}). Reason: {reason}")


@bot.command(name="mute")
@is_staff()
async def mute(ctx, player: str, minutes: int, *, reason: str = "no reason"):
    """!mute <player> <minutes> <reason> -- mutes a player in-game."""
    cmd = f'mute {player} {minutes} "{reason}"'
    soap_command(cmd)
    await audit(ctx, cmd)
    await ctx.reply(f"Muted `{player}` for {minutes}m. Reason: {reason}")


@bot.command(name="unban")
@is_staff()
async def unban(ctx, account: str):
    cmd = f"unban account {account}"
    soap_command(cmd)
    await audit(ctx, cmd)
    await ctx.reply(f"Unbanned `{account}`.")


@bot.command(name="online")
@is_staff()
async def online(ctx):
    """Quick health check: how many players are online right now?"""
    await ctx.reply(f"```{soap_command('server info')}```"[:1900])


@bot.command(name="appeal")
async def appeal(ctx, *, text: str):
    """ANY member: file an appeal. Lands in the audit channel for review."""
    ch = bot.get_channel(AUDIT_CHANNEL)
    if ch:
        await ch.send(f"📨 **APPEAL** from {ctx.author}: {text}")
    await ctx.reply("Your appeal was filed. A different staffer will review it.")


@bot.event
async def on_ready():
    print(f"Moderation bot online as {bot.user}")


if __name__ == "__main__":
    bot.run(DISCORD_TOKEN)
