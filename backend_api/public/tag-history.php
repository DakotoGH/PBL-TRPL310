<?php

declare(strict_types=1);

header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: GET, POST, OPTIONS');
header('Access-Control-Allow-Headers: Accept, Content-Type, Authorization');
header('Cache-Control: no-store, max-age=0');
header('Content-Type: application/json; charset=utf-8');
require_once dirname(__DIR__) . '/lib/auth_helpers.php';

function respond(int $status, array $body): void
{
    http_response_code($status);
    echo json_encode($body, JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE);
    exit;
}

if (($_SERVER['REQUEST_METHOD'] ?? 'GET') === 'OPTIONS') {
    http_response_code(204);
    exit;
}

$method = strtoupper((string) ($_SERVER['REQUEST_METHOD'] ?? 'GET'));
if (!in_array($method, ['GET', 'POST'], true)) {
    header('Allow: GET, POST, OPTIONS');
    respond(405, ['error' => ['message' => 'Method not allowed.']]);
}

$configPath = dirname(__DIR__) . '/config.local.php';
if (!is_file($configPath)) {
    respond(503, ['error' => ['message' => 'Konfigurasi API belum tersedia.']]);
}

$config = require $configPath;
$firebaseUid = apiFirebaseUid($config);
$allowedTags = [
    'Aplikasi Web', 'Aplikasi Mobile', 'Sistem Skala Industri',
    'Kecerdasan Buatan', 'Rekayasa Data', 'Komputasi Awan', 'Flutter', 'Laravel',
    'Aplikasi Praktis', 'Basis Data', 'Pemrograman Web', 'Jaringan Komputer',
    'Sistem Informasi', 'Administrasi Server', 'PHP', 'MySQL',
    'Desain Antarmuka', 'Desain Grafis', 'Produksi Video', 'Produksi Audio',
    'Media Interaktif', 'Identitas Merek', 'Figma',
    'Keamanan Jaringan', 'Keamanan Aplikasi', 'Forensik Digital',
    'Pengujian Keamanan', 'Kriptografi', 'Deteksi Serangan Siber',
    'Animasi 2D', 'Animasi 3D', 'Pemodelan 3D', 'Desain Karakter',
    'Efek Visual', 'Grafis Gerak', 'Blender',
    'Pembuatan Game', 'Game 2D', 'Game 3D', 'Realitas Virtual',
    'Realitas Tertambah', 'Desain Mekanik Game', 'Unity',
    'Pemetaan Digital', 'Sistem Informasi Geografis', 'Penginderaan Jauh',
    'Survei Wilayah', 'Pemetaan 3D', 'Fotogrametri',
];

try {
    $pdo = new PDO(
        $config['dsn'],
        $config['username'],
        $config['password'],
        [
            PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
            PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
            PDO::ATTR_EMULATE_PREPARES => false,
        ],
    );

    if ($method === 'POST') {
        $payload = json_decode((string) file_get_contents('php://input'), true);
        $requestedTags = is_array($payload) && is_array($payload['tags'] ?? null)
            ? $payload['tags']
            : null;
        if ($requestedTags === null || count($requestedTags) > count($allowedTags)) {
            respond(400, ['error' => ['message' => 'Format tag tidak valid.']]);
        }

        $allowedLookup = array_fill_keys($allowedTags, true);
        $tags = [];
        foreach ($requestedTags as $tag) {
            if (!is_string($tag) || !isset($allowedLookup[$tag])) {
                respond(400, ['error' => ['message' => 'Daftar berisi tag yang tidak dikenal.']]);
            }
            if (!in_array($tag, $tags, true)) {
                $tags[] = $tag;
            }
        }

        if ($tags !== []) {
            $pdo->beginTransaction();
            $upsert = $pdo->prepare(
                'INSERT INTO user_tag_history
                    (firebase_uid, tag_name, last_used_at, use_count)
                 VALUES (:firebase_uid, :tag_name,
                         TIMESTAMPADD(MICROSECOND, :insert_offset, CURRENT_TIMESTAMP(6)), 1)
                 ON DUPLICATE KEY UPDATE
                    last_used_at = TIMESTAMPADD(MICROSECOND, :update_offset, CURRENT_TIMESTAMP(6)),
                    use_count = use_count + 1',
            );
            foreach ($tags as $index => $tag) {
                $upsert->execute([
                    'firebase_uid' => $firebaseUid,
                    'tag_name' => $tag,
                    'insert_offset' => $index,
                    'update_offset' => $index,
                ]);
            }
            $pdo->commit();
        }
    }

    $recent = $pdo->prepare(
        'SELECT tag_name
         FROM user_tag_history
         WHERE firebase_uid = :firebase_uid
         ORDER BY last_used_at DESC, use_count DESC, tag_name ASC
         LIMIT 5',
    );
    $recent->execute(['firebase_uid' => $firebaseUid]);
    respond(200, [
        'data' => array_column($recent->fetchAll(), 'tag_name'),
    ]);
} catch (Throwable $error) {
    if (isset($pdo) && $pdo instanceof PDO && $pdo->inTransaction()) {
        $pdo->rollBack();
    }
    error_log('V-EduMatch tag history API error: ' . $error->getMessage());
    respond(500, ['error' => ['message' => 'Riwayat tag belum bisa disimpan.']]);
}
