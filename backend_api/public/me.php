<?php

declare(strict_types=1);

header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: GET, OPTIONS');
header('Access-Control-Allow-Headers: Accept, Authorization');
header('Cache-Control: no-store, max-age=0');
header('Content-Type: application/json; charset=utf-8');
require_once dirname(__DIR__) . '/lib/auth_helpers.php';

if (($_SERVER['REQUEST_METHOD'] ?? 'GET') === 'OPTIONS') {
    http_response_code(204);
    exit;
}
if (($_SERVER['REQUEST_METHOD'] ?? 'GET') !== 'GET') {
    header('Allow: GET, OPTIONS');
    apiRespond(405, ['error' => ['message' => 'Method not allowed.']]);
}

$configPath = dirname(__DIR__) . '/config.local.php';
if (!is_file($configPath)) {
    apiRespond(503, ['error' => ['message' => 'Konfigurasi API belum tersedia.']]);
}

try {
    $config = require $configPath;
    $uid = apiFirebaseUid($config);
    $pdo = apiPdo($config);
    $statement = $pdo->prepare(
        'SELECT role FROM users WHERE firebase_uid = :firebase_uid LIMIT 1',
    );
    $statement->execute(['firebase_uid' => $uid]);
    $row = $statement->fetch();
    apiRespond(200, ['data' => ['role' => $row['role'] ?? 'user']]);
} catch (Throwable $error) {
    error_log('V-EduMatch current user API error: ' . $error->getMessage());
    apiRespond(500, ['error' => ['message' => 'Status akun belum bisa dimuat.']]);
}
