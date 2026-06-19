# =============================================================================
# 31-website-end-to-end.sh
# A complete, in-order walkthrough: from "core is running" to "a stranger
# registered on the website and is standing in Stormwind, and a vote button
# mailed them gold."  AzerothCore names shown; for TrinityCore drop the
# `acore_` DB prefix and use SOAP uri `urn:TC` instead of `urn:AC`.
#
# This is a TRANSCRIPT, not a script to blindly run -- read each block and run
# the relevant piece in the right place (MySQL client, worldserver console,
# worldserver.conf, your web host, the player's PC).
# =============================================================================


# ---------------------------------------------------------------------------
# STEP 0 -- Confirm the realm itself works before adding a website.
# In the worldserver console:
# ---------------------------------------------------------------------------
#   server info        # should print uptime + player count
#   account create gmtest gmtest
#   account set gmlevel gmtest 3 -1
# Log in with the client as gmtest/gmtest. If THAT fails, fix the realm first
# (see lesson 00-install / 01-engine). A website cannot fix a broken realm.


# ---------------------------------------------------------------------------
# STEP 1 -- Point the realm at an address players can actually reach.
# Run in acore_auth (HeidiSQL / mysql). Single realm on a public IP:
# ---------------------------------------------------------------------------
# UPDATE realmlist SET
#   name        = 'My Realm',
#   address     = '203.0.113.10',     -- your PUBLIC IP or domain
#   localAddress= '192.168.1.50',     -- your LAN IP (split-horizon)
#   localSubnetMask = '255.255.255.0',
#   port        = 8085,               -- worldserver, NOT 3724
#   icon        = 0,                  -- 0 normal, 1 PvP, 6 RP
#   timezone    = 1,
#   allowedSecurityLevel = 0,         -- 0 = everyone can log in
#   gamebuild   = 12340               -- 3.3.5a
# WHERE id = 1;
#
# Router: forward TCP 3724 (auth) and 8085 (world) to the server.
# Do NOT forward 3306 (MySQL) or 7878 (SOAP).


# ---------------------------------------------------------------------------
# STEP 2 -- Create a least-privilege MySQL user for the website.
# Run as root in mysql. Website never uses the core's all-powerful user.
# ---------------------------------------------------------------------------
# CREATE USER 'web_reg'@'localhost' IDENTIFIED BY 'CHANGE_ME_long_random';
# GRANT SELECT, INSERT ON acore_auth.account            TO 'web_reg'@'localhost';
# GRANT SELECT          ON acore_auth.realmlist         TO 'web_reg'@'localhost';
# GRANT SELECT          ON acore_characters.characters  TO 'web_reg'@'localhost';
# FLUSH PRIVILEGES;
# (Full version with a separate read-only armory user is in
#  files/31-website-account-admin.sql.)


# ---------------------------------------------------------------------------
# STEP 3 -- Enable SOAP so the website can mail rewards / create accounts.
# Edit worldserver.conf, then RESTART the worldserver (conf is read at boot;
# `reload config` does NOT pick up SOAP settings).
# ---------------------------------------------------------------------------
#   SOAP.Enabled = 1
#   SOAP.IP      = 127.0.0.1     # localhost ONLY
#   SOAP.Port    = 7878
#
# Then in the worldserver console make the website's GM account:
#   account create soapbot a-long-random-soap-password
#   account set gmlevel soapbot 3 -1
#
# Smoke-test SOAP from the server box with curl (uri=urn:AC for AzerothCore):
curl -s http://127.0.0.1:7878/ \
  -u soapbot:a-long-random-soap-password \
  -H 'Content-Type: text/xml' \
  -d '<?xml version="1.0" encoding="UTF-8"?>
<SOAP-ENV:Envelope xmlns:SOAP-ENV="http://schemas.xmlsoap.org/soap/envelope/" xmlns:ns1="urn:AC">
  <SOAP-ENV:Body>
    <ns1:executeCommand><command>server info</command></ns1:executeCommand>
  </SOAP-ENV:Body>
</SOAP-ENV:Envelope>'
# A 200 with uptime text = SOAP works. 401 = bad creds. Connection refused =
# SOAP.Enabled=0 or you didn't restart.


# ---------------------------------------------------------------------------
# STEP 4 -- A stranger registers on the website.
# The page runs files/31-website-srp6-register.php which:
#   user = strtoupper('alice'); pass = strtoupper('hunter2')
#   salt = 32 random bytes
#   h1   = SHA1(USER : PASS)
#   x    = SHA1(salt . h1) read LITTLE-ENDIAN
#   verifier = g^x mod N, stored 32-byte LITTLE-ENDIAN, zero-padded
#   INSERT INTO account (username, salt, verifier, email, reg_mail, expansion)
#   VALUES ('ALICE', :salt, :verifier, 'alice@x.com', 'alice@x.com', 2);
# NOTE expansion = 2 (WotLK) or Alice loads in but cannot use 3.3.5 content.


# ---------------------------------------------------------------------------
# STEP 5 -- Verify the row landed correctly (run in acore_auth).
# salt and verifier must each be exactly 32 bytes of BINARY (not hex text).
# ---------------------------------------------------------------------------
# SELECT username, LENGTH(salt) AS salt_len, LENGTH(verifier) AS ver_len,
#        expansion
# FROM account WHERE username = 'ALICE';
# Expect: ALICE | 32 | 32 | 2
# If salt_len/ver_len = 64 you stored HEX TEXT -> login will fail. Re-insert
# as binary (PDO PARAM_LOB).


# ---------------------------------------------------------------------------
# STEP 6 -- Alice connects.
# She edits <WoW>\Data\enUS\realmlist.wtf to ONE line:
#   set realmlist 203.0.113.10
# (Ship this file via your launcher so she never hand-edits it -- see
#  files/31-website-realmlist.wtf.)
# She logs in alice/hunter2 -> SRP6 challenge passes -> realm list appears ->
# she clicks the realm -> worldserver puts her in the character screen.
# EXPECTED IN-GAME RESULT: she creates a character and is standing in the
# starting zone. The website successfully made a playable account.


# ---------------------------------------------------------------------------
# STEP 7 -- Alice votes; the website mails her 10 gold, exactly once.
# The vote toplist's signed callback hits files/31-website-vote-reward.php,
# which records the vote (so it can't be claimed twice) and then SOAPs:
# ---------------------------------------------------------------------------
#   send money "Alicechar" "Thanks for voting!" "Here is 100000 copper" 100000
# EXPECTED IN-GAME RESULT: Alice gets a mail with 10 gold (100000 copper).
# Replay the same callback -> the script sees the vote is already recorded and
# sends NOTHING. That's the anti-farm guarantee.


# ---------------------------------------------------------------------------
# STEP 8 -- (Optional) Maintenance mode from a web button, no restart.
# Lock logins to staff (gmlevel >= 3) while you patch:
#   UPDATE realmlist SET allowedSecurityLevel = 3 WHERE id = 1;   -- closed
#   UPDATE realmlist SET allowedSecurityLevel = 0 WHERE id = 1;   -- open
# This is read live by the authserver on each login attempt -- no reload needed.
# =============================================================================
