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
    $userStatement = $pdo->prepare(
        'SELECT id FROM users WHERE firebase_uid = :firebase_uid LIMIT 1',
    );
    $userStatement->execute(['firebase_uid' => $uid]);
    $user = $userStatement->fetch();
    if (!is_array($user)) {
        apiRespond(200, ['data' => []]);
    }

    $columns = apiNotificationColumns($pdo);
    $recipientColumn = null;
    $recipientValue = null;
    foreach (
        ['user_id', 'recipient_id', 'target_user_id', 'receiver_id', 'owner_id', 'to_user_id']
        as $candidate
    ) {
        if (isset($columns[$candidate])) {
            $recipientColumn = $candidate;
            $recipientValue = (int) $user['id'];
            break;
        }
    }
    if ($recipientColumn === null) {
        foreach (['firebase_uid', 'recipient_uid', 'target_uid'] as $candidate) {
            if (isset($columns[$candidate])) {
                $recipientColumn = $candidate;
                $recipientValue = $uid;
                break;
            }
        }
    }
    if ($recipientColumn === null) {
        apiRespond(503, ['error' => ['message' => 'Struktur penerima notifikasi belum didukung.']]);
    }

    $titleColumn = null;
    foreach (['title', 'subject'] as $candidate) {
        if (isset($columns[$candidate])) {
            $titleColumn = $candidate;
            break;
        }
    }
    $messageColumn = null;
    foreach (['message', 'body', 'content', 'description', 'text', 'data', 'payload', 'metadata'] as $candidate) {
        if (isset($columns[$candidate])) {
            $messageColumn = $candidate;
            break;
        }
    }
    if ($messageColumn === null) {
        apiRespond(503, ['error' => ['message' => 'Struktur isi notifikasi belum didukung.']]);
    }

    $createdColumn = null;
    foreach (['created_at', 'sent_at', 'notification_date'] as $candidate) {
        if (isset($columns[$candidate])) {
            $createdColumn = $candidate;
            break;
        }
    }
    $order = $createdColumn === null ? '' : ' ORDER BY `' . $createdColumn . '` DESC';
    $statement = $pdo->prepare(
        'SELECT * FROM `notifications`
         WHERE `' . $recipientColumn . '` = :user_id' . $order . ' LIMIT 100',
    );
    $statement->execute(['user_id' => $recipientValue]);

    $rows = array_map(static function (array $row) use ($titleColumn, $messageColumn, $createdColumn): array {
        $message = $row[$messageColumn] ?? '';
        if (is_string($message) && in_array($messageColumn, ['data', 'payload', 'metadata'], true)) {
            $payload = json_decode($message, true);
            if (is_array($payload) && is_string($payload['reason'] ?? null)) {
                $title = is_string($payload['work_title'] ?? null)
                    ? 'Karya “' . $payload['work_title'] . '” dihapus oleh Admin'
                    : 'Karya dihapus oleh Admin';
                $message = 'Alasan: ' . $payload['reason'];
            }
        }
        return [
            'title' => (string) ($titleColumn === null ? ($title ?? 'Notifikasi') : ($row[$titleColumn] ?? 'Notifikasi')),
            'message' => is_string($message) ? $message : json_encode($message),
            'created_at' => $createdColumn === null ? null : ($row[$createdColumn] ?? null),
        ];
    }, $statement->fetchAll());

    apiRespond(200, ['data' => $rows]);
} catch (Throwable $error) {
    error_log('V-EduMatch notifications API error: ' . $error->getMessage());
    apiRespond(500, ['error' => ['message' => 'Notifikasi belum bisa dimuat.']]);
}
