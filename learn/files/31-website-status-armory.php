<?php
/**
 * 31-website-status-armory.php
 * ---------------------------------------------------------------------------
 * Two read-only website features:
 *   1) Realm STATUS  — is the realm online, and how many players?
 *   2) ARMORY        — list characters / show a profile from the characters DB.
 *
 * Both use a READ-ONLY MySQL user (see 31-website-account-admin.sql). A website
 * never needs to write to the characters DB; SELECT-only means a web bug can't
 * corrupt your players' characters.
 * ---------------------------------------------------------------------------
 */

const DB_HOST   = '127.0.0.1';
const AUTH_DB   = 'acore_auth';          // TrinityCore: auth
const CHARS_DB  = 'acore_characters';    // TrinityCore: characters
const DB_USER   = 'web_read';
const DB_PASS   = 'change-me';

function pdo(string $db): PDO {
    return new PDO("mysql:host=" . DB_HOST . ";dbname=$db;charset=utf8mb4",
        DB_USER, DB_PASS, [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION]);
}

/**
 * Realm status by checking if the worldserver TCP port answers.
 * This is the robust way (DB `realmlist.flag` only updates on graceful stop).
 */
function realm_online(string $host = '127.0.0.1', int $port = 8085, float $timeout = 2.0): bool {
    $fp = @fsockopen($host, $port, $errno, $errstr, $timeout);
    if ($fp) { fclose($fp); return true; }
    return false;
}

/** Count currently-online characters (the world updates `online` live). */
function players_online(): int {
    $row = pdo(CHARS_DB)->query("SELECT COUNT(*) c FROM characters WHERE online = 1")->fetch();
    return (int)($row['c'] ?? 0);
}

/** Top characters by level for an armory ladder. race/class are numeric IDs. */
function top_characters(int $limit = 20): array {
    $stmt = pdo(CHARS_DB)->prepare(
        "SELECT name, level, race, class, gender, totaltime, online
         FROM characters
         WHERE deleteInfos_Name IS NULL          -- hide deleted chars
         ORDER BY level DESC, totaltime DESC
         LIMIT :lim");
    $stmt->bindValue(':lim', $limit, PDO::PARAM_INT);
    $stmt->execute();
    return $stmt->fetchAll(PDO::FETCH_ASSOC);
}

/** One character's public profile by name. */
function character_profile(string $name): ?array {
    $stmt = pdo(CHARS_DB)->prepare(
        "SELECT name, level, race, class, gender, money, totaltime, online,
                map, zone, totalKills
         FROM characters WHERE name = :n AND deleteInfos_Name IS NULL");
    $stmt->execute([':n' => $name]);
    return $stmt->fetch(PDO::FETCH_ASSOC) ?: null;
}

// ---- Demo output -----------------------------------------------------------
header('Content-Type: text/plain');
$online = realm_online();
echo "Realm: " . ($online ? "ONLINE" : "OFFLINE") . "\n";
if ($online) {
    echo "Players online: " . players_online() . "\n\n";
    echo "Top characters:\n";
    foreach (top_characters(10) as $c) {
        printf("  %-16s lvl %-2d %s\n", $c['name'], $c['level'], $c['online'] ? '(online)' : '');
    }
}
?>
