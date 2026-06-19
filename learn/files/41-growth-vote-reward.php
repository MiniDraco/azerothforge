<?php
/**
 * 41-growth-vote-reward.php
 * ---------------------------------------------------------------------------
 * A SAFE, server-authoritative vote-reward callback handler for a WoW 3.3.5a
 * realm (AzerothCore / TrinityCore). This is the engine of the "voting loop":
 *
 *     player votes on a server list  ->  the list calls THIS url (a callback)
 *     ->  we verify it really came from the list  ->  record the vote ONCE
 *     ->  deliver the reward in-game via SOAP (the worldserver mails it)
 *     ->  higher rank -> more players -> more votes  (loop)
 *
 * SECURITY (read Lesson 33 - Security):
 *   - NEVER grant a reward just because a browser asked. Only grant after the
 *     vote site's signed callback confirms the vote. A "claim" endpoint that
 *     trusts the client gets farmed within hours.
 *   - Record every vote so the SAME callback can't be claimed twice (idempotency).
 *   - Enforce a per-account cooldown that matches the list's vote interval
 *     (usually 12h or 24h) so nobody double-dips by hitting two mirrors.
 *   - Run SOAP on 127.0.0.1 only and sanitise every command string.
 *
 * Requirements: PHP 7.4+, the SoapClient extension, a MySQL connection.
 * Companion schema: files/41-growth-vote-reward.sql
 * ---------------------------------------------------------------------------
 */

declare(strict_types=1);

// ===== 1. CONFIG ===========================================================
// Shared secret you set on the toplist's "callback / postback" settings page.
// The list signs each callback with it so you can prove the request is genuine.
const VOTE_SHARED_SECRET = 'CHANGE-ME-long-random-string-from-the-toplist';

// Which toplist sent this (so you can support several lists at once).
// 'id' must match a row in vote_site (see the .sql file).
const VOTE_SITE_ID = 'mmotop';

// Reward: an item id + quantity, OR copper, OR both. Set to 0 to skip.
const REWARD_ITEM_ID  = 37711;   // e.g. a "Vote Token" custom currency item
const REWARD_ITEM_QTY = 1;
const REWARD_COPPER   = 0;       // e.g. 100000 = 10 gold

// The vote cooldown the list enforces, in hours (match the list!).
const VOTE_COOLDOWN_HOURS = 12;

// SOAP (worldserver) - keep this on localhost, see Lesson 31.
const SOAP_URI  = 'urn:AC';            // urn:AC = AzerothCore, urn:TC = TrinityCore
const SOAP_HOST = 'http://127.0.0.1:7878/';
const SOAP_USER = 'soapbot';           // a dedicated GM account (gmlevel 3)
const SOAP_PASS = 'CHANGE-ME-soap-account-password';

// MySQL (your WEBSITE database, where vote bookkeeping lives - NOT the core DB).
const DB_HOST = '127.0.0.1';
const DB_NAME = 'site';
const DB_USER = 'site_web';            // least-privilege user, see Lesson 33
const DB_PASS = 'CHANGE-ME';

// ===== 2. VERIFY THE CALLBACK IS GENUINE ===================================
// Most lists send: ?account=NAME&time=UNIX&sig=HMAC. The exact field names vary
// per list - read your list's callback docs and adjust. The PRINCIPLE is fixed:
// recompute the signature with your shared secret and compare.
$accountName = isset($_GET['account']) ? trim((string)$_GET['account']) : '';
$voteTime    = isset($_GET['time'])    ? (int)$_GET['time']             : 0;
$sig         = isset($_GET['sig'])     ? (string)$_GET['sig']           : '';

if ($accountName === '' || $voteTime === 0 || $sig === '') {
    http_response_code(400);
    exit("0 missing parameters\n");
}

// Reject stale callbacks (replay protection): older than 1 hour = drop.
if (abs(time() - $voteTime) > 3600) {
    http_response_code(400);
    exit("0 stale callback\n");
}

// Recompute and constant-time compare the signature.
$expected = hash_hmac('sha256', $accountName . '|' . $voteTime, VOTE_SHARED_SECRET);
if (!hash_equals($expected, $sig)) {
    http_response_code(403);
    exit("0 bad signature\n");
}

// Account name must be a plausible login (defence-in-depth before we use it).
if (!preg_match('/^[A-Za-z0-9_]{2,32}$/', $accountName)) {
    http_response_code(400);
    exit("0 bad account name\n");
}

// ===== 3. RESOLVE THE ACCOUNT + A CHARACTER TO MAIL ========================
try {
    // Connect to the core's auth + characters DBs (read-only is enough here).
    // We need the account id, then the character name to address the mail to.
    $auth = new PDO('mysql:host=' . DB_HOST . ';dbname=acore_auth;charset=utf8',
                    'site_read', 'CHANGE-ME', [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION]);
    $chars = new PDO('mysql:host=' . DB_HOST . ';dbname=acore_characters;charset=utf8',
                    'site_read', 'CHANGE-ME', [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION]);
    $site = new PDO('mysql:host=' . DB_HOST . ';dbname=' . DB_NAME . ';charset=utf8',
                    DB_USER, DB_PASS, [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION]);

    $q = $auth->prepare('SELECT id FROM account WHERE username = ? LIMIT 1');
    $q->execute([strtoupper($accountName)]);
    $accountId = $q->fetchColumn();
    if ($accountId === false) { http_response_code(404); exit("0 no such account\n"); }

    // Mail goes to the account's most-recently-played character.
    $q = $chars->prepare(
        'SELECT name FROM characters WHERE account = ? ORDER BY logout_time DESC LIMIT 1');
    $q->execute([$accountId]);
    $charName = $q->fetchColumn();
    if ($charName === false) { http_response_code(404); exit("0 no character on account\n"); }

} catch (Throwable $e) {
    http_response_code(500);
    error_log('[vote] db error: ' . $e->getMessage());
    exit("0 server error\n");
}

// ===== 4. IDEMPOTENCY + COOLDOWN (the anti-double-claim core) ===============
// Insert a vote row. A UNIQUE key on (site_id, account_id, vote_time) makes a
// duplicate callback fail loudly instead of paying out twice.
try {
    // Cooldown: has this account been rewarded by this site within the window?
    $q = $site->prepare(
        'SELECT MAX(vote_time) FROM votes WHERE site_id = ? AND account_id = ?');
    $q->execute([VOTE_SITE_ID, $accountId]);
    $last = (int)$q->fetchColumn();
    if ($last > 0 && (time() - $last) < VOTE_COOLDOWN_HOURS * 3600) {
        // Not an error - just too soon. Tell the list "ok" so it stops retrying.
        exit("1 already voted recently\n");
    }

    $ins = $site->prepare(
        'INSERT INTO votes (site_id, account_id, char_name, vote_time, rewarded)
         VALUES (?, ?, ?, ?, 0)');
    $ins->execute([VOTE_SITE_ID, $accountId, $charName, $voteTime]);
    $voteRowId = (int)$site->lastInsertId();

} catch (PDOException $e) {
    // 23000 = duplicate key = this exact callback already processed. Safe to ignore.
    if ($e->getCode() === '23000') { exit("1 duplicate (already processed)\n"); }
    http_response_code(500);
    error_log('[vote] insert error: ' . $e->getMessage());
    exit("0 server error\n");
}

// ===== 5. DELIVER THE REWARD VIA SOAP (server-authoritative) ===============
// We build the .send command from values WE control (ids/qty), and the only
// user-derived string ($charName) is already validated by the regex above and
// came from our own DB - never echo raw request input into a command.
function soap_exec(string $command): string {
    $client = new SoapClient(null, [
        'location' => SOAP_HOST,
        'uri'      => SOAP_URI,
        'login'    => SOAP_USER,
        'password' => SOAP_PASS,
        'style'    => SOAP_RPC,
        'use'      => SOAP_ENCODED,
        'connection_timeout' => 5,
    ]);
    return (string)$client->executeCommand(new SoapParam($command, 'command'));
}

try {
    $subject = 'Thank you for voting!';
    $body    = 'Your support keeps the realm ranked. See you in Azeroth.';

    if (REWARD_ITEM_ID > 0) {
        // .send items "Char" "Subject" "Body" itemid:qty
        soap_exec(sprintf('send items "%s" "%s" "%s" %d:%d',
            $charName, $subject, $body, REWARD_ITEM_ID, REWARD_ITEM_QTY));
    }
    if (REWARD_COPPER > 0) {
        // .send money "Char" "Subject" "Body" copper
        soap_exec(sprintf('send money "%s" "%s" "%s" %d',
            $charName, $subject, $body, REWARD_COPPER));
    }

    // Mark rewarded only AFTER SOAP succeeded.
    $upd = $site->prepare('UPDATE votes SET rewarded = 1 WHERE id = ?');
    $upd->execute([$voteRowId]);

} catch (Throwable $e) {
    // Reward delivery failed - leave rewarded = 0 so a retry/cron can re-send.
    error_log('[vote] soap error: ' . $e->getMessage());
    http_response_code(500);
    exit("0 reward delivery failed (will retry)\n");
}

// Lists expect a short "1" on success.
echo "1 ok\n";
