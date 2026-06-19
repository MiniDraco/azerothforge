<?php
/**
 * 31-website-soap-client.php
 * ---------------------------------------------------------------------------
 * Call the LIVE worldserver from your website over SOAP. This is how a web
 * button ("claim reward", "create account", "server announce", "send mail")
 * runs a real in-game GM command.
 *
 * Works on AzerothCore and TrinityCore — the SOAP interface is the same:
 * one method, executeCommand, which runs any console/GM command string.
 *
 * SERVER SIDE (worldserver.conf), enable SOAP first:
 *   SOAP.Enabled = 1
 *   SOAP.IP      = 127.0.0.1     # localhost ONLY — never expose this port
 *   SOAP.Port    = 7878
 * Then create a dedicated GM account for the website and give it the SECURITY
 * level the commands you call require (often 3). In-game / console:
 *   .account create soapbot a-long-random-password
 *   .account set gmlevel soapbot 3 -1
 *
 * SECURITY (lesson 33): SOAP is god-mode-over-HTTP. Keep it on 127.0.0.1,
 * use a unique account, store its password outside web root, and validate /
 * sanitise every command string you build from user input.
 * ---------------------------------------------------------------------------
 */

const SOAP_HOST = '127.0.0.1';
const SOAP_PORT = 7878;
const SOAP_USER = 'SOAPBOT';        // uppercase, the GM account above
const SOAP_PASS = 'a-long-random-password';

/**
 * Run one server command and return its text output.
 * Throws SoapFault on connection/auth failure.
 */
function soap_command(string $command): string {
    $uri = 'http://' . SOAP_USER . ':' . SOAP_PASS . '@' . SOAP_HOST . ':' . SOAP_PORT . '/';
    $client = new SoapClient(null, [
        'location'   => $uri,
        'uri'        => 'urn:AC',          // AzerothCore. TrinityCore: 'urn:TC'
        'style'      => SOAP_RPC,
        'login'      => SOAP_USER,
        'password'   => SOAP_PASS,
        'exceptions' => true,
        'connection_timeout' => 5,
    ]);
    // executeCommand is the only SOAP method; it runs the command as console.
    return $client->executeCommand(new SoapParam($command, 'command'));
}

// ---- Example uses ----------------------------------------------------------
if (php_sapi_name() === 'cli') {
    try {
        // Server-wide announcement.
        echo soap_command('announce A SOAP message from the website!') . "\n";

        // Create an account (alternative to the SRP6 PHP — the server hashes it for you).
        // echo soap_command('account create newguy somepassword') . "\n";

        // Send in-game mail with attached gold/item as a vote/donation reward.
        // Format: .send mail <name> "<subject>" "<body>" [itemid:count] (varies by core).
        // echo soap_command('send mail Thrall "Vote reward" "Thanks for voting!" 49426:1') . "\n";

        // Kick a player by name.
        // echo soap_command('kick Badguy') . "\n";
    } catch (SoapFault $e) {
        fwrite(STDERR, "SOAP error: {$e->getMessage()}\n");
    }
}
?>
