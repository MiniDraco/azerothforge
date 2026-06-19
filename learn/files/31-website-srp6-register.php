<?php
/**
 * 31-website-srp6-register.php
 * ---------------------------------------------------------------------------
 * Minimal, CORRECT account registration for WoW 3.3.5a (WotLK) servers.
 * Works with AzerothCore AND TrinityCore (both use SRP6 salt+verifier on 3.3.5).
 *
 * THE CRITICAL DETAIL: the password is NEVER stored. The server stores a
 * SRP6 "verifier" derived from a random "salt" and the SHA1 of the
 * UPPERCASED "USERNAME:PASSWORD" string. Get the uppercasing or the byte
 * order wrong and the account exists but can never log in.
 *
 * SRP6 parameters for 3.3.5 (fixed, do not change):
 *   N (prime, 32 bytes, little-endian when used as bytes):
 *     894B645E89E1535BBDAD5B8B290650530801B18EBFBF5E8FAB3C82872A3E9BB7
 *   g (generator) = 7
 *
 * verifier = g ^ x  (mod N)   where   x = SHA1( salt | SHA1(UPPER(user):UPPER(pass)) )
 * Both salt and verifier are stored as 32-byte LITTLE-ENDIAN blobs.
 * ---------------------------------------------------------------------------
 * SECURITY NOTES (read lesson 33-security):
 *   - Use a DEDICATED MySQL user that can only INSERT/SELECT on acore_auth.account.
 *   - Always use prepared statements (done below) — never string-concat SQL.
 *   - Rate-limit this endpoint and add a CAPTCHA in production.
 *   - Run the site behind HTTPS so the password isn't sniffed in transit.
 */

// ---- DB CONFIG (edit these) ------------------------------------------------
const DB_HOST = '127.0.0.1';
const DB_NAME = 'acore_auth';      // TrinityCore default: 'auth'
const DB_USER = 'web_register';    // limited user, see lesson 33
const DB_PASS = 'change-me';
const REALM_EXPANSION = 2;         // 2 = Wrath of the Lich King (3.3.5a)

// 3.3.5 SRP6 constants
const SRP6_N_HEX = '894B645E89E1535BBDAD5B8B290650530801B18EBFBF5E8FAB3C82872A3E9BB7';
const SRP6_g     = '7';

/**
 * Compute the SRP6 (salt, verifier) pair for a username/password.
 * Returns ['salt' => binary32, 'verifier' => binary32].
 */
function srp6_register(string $username, string $password): array {
    // 1. Uppercase both. WoW 3.3.5 hashes the UPPERCASE forms.
    $username = strtoupper($username);
    $password = strtoupper($password);

    // 2. Random 32-byte salt.
    $salt = random_bytes(32);

    // 3. h1 = SHA1("USER:PASS") as raw bytes.
    $h1 = sha1($username . ':' . $password, true);

    // 4. h2 = SHA1(salt | h1) as raw bytes, then read as a LITTLE-ENDIAN int => x.
    $h2 = sha1($salt . $h1, true);
    $x  = gmp_import($h2, 1, GMP_LSW_FIRST | GMP_LITTLE_ENDIAN);

    // 5. verifier = g^x mod N.
    $N = gmp_init(SRP6_N_HEX, 16);
    $g = gmp_init(SRP6_g, 10);
    $verifier_num = gmp_powm($g, $x, $N);

    // 6. Export verifier as 32-byte LITTLE-ENDIAN, zero-padded.
    $verifier = gmp_export($verifier_num, 1, GMP_LSW_FIRST | GMP_LITTLE_ENDIAN);
    $verifier = str_pad($verifier, 32, "\x00", STR_PAD_RIGHT);

    return ['salt' => $salt, 'verifier' => $verifier];
}

function create_account(string $username, string $password): string {
    if (strlen($username) < 3 || strlen($username) > 16) return 'Username must be 3-16 chars.';
    if (strlen($password) < 6 || strlen($password) > 16) return 'Password must be 6-16 chars.';
    if (!ctype_alnum($username))                          return 'Username must be letters/numbers only.';

    $pdo = new PDO(
        'mysql:host=' . DB_HOST . ';dbname=' . DB_NAME . ';charset=utf8mb4',
        DB_USER, DB_PASS,
        [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION]
    );

    // Reject duplicates (account.username is UNIQUE; this gives a friendly message).
    $check = $pdo->prepare('SELECT 1 FROM account WHERE username = ?');
    $check->execute([strtoupper($username)]);
    if ($check->fetch()) return 'That username is already taken.';

    $srp = srp6_register($username, $password);

    // AzerothCore column names. TrinityCore uses the same salt/verifier columns.
    $sql = 'INSERT INTO account (username, salt, verifier, email, reg_mail, joindate, expansion)
            VALUES (:u, :salt, :verifier, :email, :email, NOW(), :exp)';
    $stmt = $pdo->prepare($sql);
    $stmt->bindValue(':u',        strtoupper($username));
    $stmt->bindValue(':salt',     $srp['salt'],     PDO::PARAM_LOB);
    $stmt->bindValue(':verifier', $srp['verifier'], PDO::PARAM_LOB);
    $stmt->bindValue(':email',    '');               // optional; collect for password resets
    $stmt->bindValue(':exp',      REALM_EXPANSION, PDO::PARAM_INT);
    $stmt->execute();

    return 'OK';
}

// ---- Simple form handler ---------------------------------------------------
if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $result = create_account($_POST['username'] ?? '', $_POST['password'] ?? '');
    header('Content-Type: text/plain');
    echo $result === 'OK' ? "Account created! Set realmlist and log in." : "Error: $result";
    exit;
}
?>
<!doctype html>
<form method="post">
  <input name="username" placeholder="Username" required>
  <input name="password" type="password" placeholder="Password" required>
  <button>Register</button>
</form>
