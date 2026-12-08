<?php

declare(strict_types=1);

header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: DELETE, OPTIONS');
header('Access-Control-Allow-Headers: Accept, Content-Type, Authorization, X-Admin-Session');
header('Cache-Control: no-store, max-age=0');
header('Content-Type: application/json; charset=utf-8');
require_once dirname(__DIR__) . '/lib/auth_helpers.php';
require_once dirname(__DIR__) . '/lib/admin_auth.php';

if (($_SERVER['REQUEST_METHOD'] ?? 'GET') === 'OPTIONS') {
    http_response_code(204);
    exit;
}
if (($_SERVER['REQUEST_METHOD'] ?? 'GET') !== 'DELETE') {
    header('Allow: DELETE, OPTIONS');
    apiRespond(405, ['error' => ['message' => 'Method not allowed.']]);
}

$workId = filter_var($GLOBALS['vex_work_id'] ?? null, FILTER_VALIDATE_INT);
if ($workId === false || $workId === null || $workId < 1) {
    apiRespond(400, ['error' => ['message' => 'ID karya tidak valid.']]);
}

$payload = json_decode((string) file_get_contents('php://input'), true);
$reason = is_array($payload) ? trim((string) ($payload['reason'] ?? '')) : '';
if ($reason === '' || (function_exists('mb_strlen') ? mb_strlen($reason) : strlen($reason)) > 1000) {
    apiRespond(422, ['error' => ['message' => 'Alasan wajib diisi (maksimal 1000 karakter).']]);
}

$configPath = dirname(__DIR__) . '/config.local.php';
if (!is_file($configPath)) {
    apiRespond(503, ['error' => ['message' => 'Konfigurasi API belum tersedia.']]);
}

try {
    $config = require $configPath;
    $pdo = apiPdo($config);
    $firebaseUid = apiAdminAuthenticatedUid($pdo, $config);

    $adminStatement = $pdo->prepare(
        'SELECT id, role FROM users WHERE firebase_uid = :firebase_uid LIMIT 1',
    );
    $adminStatement->execute(['firebase_uid' => $firebaseUid]);
    $admin = $adminStatement->fetch();
    if (!is_array($admin) || $admin['role'] !== 'admin') {
        apiRespond(403, ['error' => ['message' => 'Aksi ini hanya tersedia untuk admin.']]);
    }

    $workStatement = $pdo->prepare('SELECT * FROM works WHERE id = :id LIMIT 1');
    $workStatement->execute(['id' => $workId]);
    $work = $workStatement->fetch();
    if (!is_array($work)) {
        apiRespond(404, ['error' => ['message' => 'Karya sudah tidak ditemukan.']]);
    }

    $ownerId = null;
    $ownerUid = null;
    foreach (['user_id', 'owner_id', 'created_by', 'uploaded_by'] as $column) {
        if (isset($work[$column]) && is_numeric($work[$column])) {
            $ownerId = (int) $work[$column];
            break;
        }
    }
    foreach (['firebase_uid', 'owner_firebase_uid', 'user_firebase_uid'] as $column) {
        if (isset($work[$column]) && (string) $work[$column] !== '') {
            $ownerUid = (string) $work[$column];
            break;
        }
    }
    if ($ownerId !== null) {
        $ownerStatement = $pdo->prepare(
            'SELECT id, firebase_uid FROM users WHERE id = :id LIMIT 1',
        );
        $ownerStatement->execute(['id' => $ownerId]);
        $owner = $ownerStatement->fetch();
        if (is_array($owner)) {
            $ownerUid ??= (string) $owner['firebase_uid'];
        }
    } elseif ($ownerUid !== null) {
        $ownerStatement = $pdo->prepare(
            'SELECT id FROM users WHERE firebase_uid = :firebase_uid LIMIT 1',
        );
        $ownerStatement->execute(['firebase_uid' => $ownerUid]);
        $owner = $ownerStatement->fetch();
        if (is_array($owner)) {
            $ownerId = (int) $owner['id'];
        }
    }
    if ($ownerId === null || $ownerUid === null) {
        apiRespond(409, ['error' => ['message' => 'Pemilik karya belum terhubung dengan akun.']]);
    }

    $notificationColumns = apiNotificationColumns($pdo);
    if ($notificationColumns === []) {
        apiRespond(503, ['error' => ['message' => 'Tabel notifikasi belum tersedia.']]);
    }

    $pdo->beginTransaction();
    $boothTableCheck = $pdo->prepare(
        "SELECT 1 FROM INFORMATION_SCHEMA.TABLES
         WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'admin_work_booths' LIMIT 1",
    );
    $boothTableCheck->execute();
    if ($boothTableCheck->fetchColumn()) {
        $pdo->prepare('DELETE FROM admin_work_booths WHERE work_id = :work_id')
            ->execute(['work_id' => (string) $workId]);
    }
    $deleteStatement = $pdo->prepare('DELETE FROM works WHERE id = :id');
    $deleteStatement->execute(['id' => $workId]);
    if ($deleteStatement->rowCount() !== 1) {
        throw new RuntimeException('Work was not deleted.');
    }

    apiInsertWorkRemovalNotification(
        $pdo,
        $notificationColumns,
        $ownerId,
        $ownerUid,
        (int) $admin['id'],
        (string) ($work['title'] ?? 'Karya'),
        $reason,
    );
    $pdo->commit();

    apiRespond(200, ['data' => ['id' => (int) $workId, 'deleted' => true]]);
} catch (PDOException $error) {
    if (isset($pdo) && $pdo instanceof PDO && $pdo->inTransaction()) {
        $pdo->rollBack();
    }
    error_log('V-EduMatch work delete API error: ' . $error->getMessage());
    apiRespond(500, ['error' => ['message' => 'Karya gagal dihapus. Periksa relasi database dan hak akses API.']]);
} catch (Throwable $error) {
    if (isset($pdo) && $pdo instanceof PDO && $pdo->inTransaction()) {
        $pdo->rollBack();
    }
    error_log('V-EduMatch work delete API error: ' . $error->getMessage());
    apiRespond(500, ['error' => ['message' => 'Notifikasi gagal dibuat; penghapusan dibatalkan.']]);
}
