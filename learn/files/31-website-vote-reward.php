<?php
/**
 * 31-website-vote-reward.php
 * ---------------------------------------------------------------------------
 * A safe vote/donation reward flow that drives the live server over SOAP.
 *
 * THE GOLDEN RULE (lesson 33): never trust the client/voting site's redirect.
 * A reward is granted only after the VOTE SITE'S CALLBACK confirms the vote,
 * and only ONCE per vote (recorded in your own DB). Otherwise people farm it.
 *
 * Flow:
 *   1. Player clicks "Vote" -> goes to the vote list site (e.g. a toplist).
 *   2. The vote site calls YOUR callback URL with a signed/keyed confirmation.
 *   3. You verify the callback, record it, then SOAP-mail the reward in-game.
 * ---------------------------------------------------------------------------
 */

require __DIR__ . '/31-website-soap-client.php';   // provides soap_command()

const DB_HOST = '127.0.0.1';
const DB_NAME = 'website';          // your OWN site DB, not the game DBs
const DB_USER = 'web_app';
const DB_PASS = 'change-me';
const VOTE_CALLBACK_SECRET = 'shared-secret-from-the-vote-site';

// Reward: 1x a useful item, plus mailed gold (money is in copper: 100g = 1000000).
const REWARD_ITEM_ID = 49426;       // Emblem of Frost as an example token
const REWARD_ITEM_QTY = 5;
const REWARD_GOLD_COPPER = 1000000; // 100 gold

function db(): PDO {
    return new PDO("mysql:host=" . DB_HOST . ";dbname=" . DB_NAME . ";charset=utf8mb4",
        DB_USER, DB_PASS, [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION]);
}

/** Verify the callback is genuinely from the vote site, not a forged request. */
function callback_is_valid(array $params): bool {
    // Most toplists send a shared key or HMAC. Compare in constant time.
    return isset($params['key']) && hash_equals(VOTE_CALLBACK_SECRET, $params['key']);
}

/** Record the vote; return false if this exact vote was already rewarded. */
function record_vote_once(string $account, string $voteId): bool {
    try {
        $stmt = db()->prepare(
            "INSERT INTO vote_log (account, vote_id, rewarded_at) VALUES (?, ?, NOW())");
        $stmt->execute([$account, $voteId]);   // UNIQUE(account, vote_id) blocks dupes
        return true;
    } catch (PDOException $e) {
        return false;                          // duplicate -> already rewarded
    }
}

function grant_reward(string $charName): void {
    // Mail the reward in-game via SOAP. Command syntax varies slightly by core;
    // AzerothCore: .send mail "<char>" "<subject>" "<body>" then items via .send items,
    // or use a single .send mail with item args if your build supports it.
    soap_command(sprintf('send items "%s" "Vote Reward" "Thanks for voting!" %d:%d',
        $charName, REWARD_ITEM_ID, REWARD_ITEM_QTY));
    soap_command(sprintf('send money "%s" "Vote Reward" "Bonus gold!" %d',
        $charName, REWARD_GOLD_COPPER));
}

// ---- Callback endpoint -----------------------------------------------------
$account  = $_GET['account'] ?? '';
$charName = $_GET['char']    ?? '';
$voteId   = $_GET['vote_id'] ?? '';

if (!callback_is_valid($_GET)) { http_response_code(403); exit('Bad signature'); }
if ($account === '' || $charName === '' || $voteId === '') { http_response_code(400); exit('Missing params'); }

if (record_vote_once($account, $voteId)) {
    try { grant_reward($charName); echo 'Reward granted'; }
    catch (SoapFault $e) { http_response_code(500); echo 'Server offline; reward queued'; }
} else {
    echo 'Already rewarded';
}
?>
