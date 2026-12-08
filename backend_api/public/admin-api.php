<?php

declare(strict_types=1);

header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: GET, POST, DELETE, OPTIONS');
header('Access-Control-Allow-Headers: Accept, Content-Type, Authorization, X-Admin-Session');
header('Cache-Control: no-store, max-age=0');
header('Content-Type: application/json; charset=utf-8');
require_once dirname(__DIR__) . '/lib/auth_helpers.php';
require_once dirname(__DIR__) . '/lib/admin_auth.php';

if (($_SERVER['REQUEST_METHOD'] ?? 'GET') === 'OPTIONS') {
    http_response_code(204);
    exit;
}

$action = (string) ($GLOBALS['vex_admin_action'] ?? '');
$method = strtoupper((string) ($_SERVER['REQUEST_METHOD'] ?? 'GET'));
if (
    ($action === 'dashboard' && $method !== 'GET')
    || (in_array($action, ['approve', 'create-booth', 'login-ticket', 'redeem-ticket', 'logout'], true) && $method !== 'POST')
    || ($action === 'delete-booth' && $method !== 'DELETE')
) {
    header('Allow: GET, POST, DELETE, OPTIONS');
    apiRespond(405, ['error' => ['message' => 'Metode permintaan tidak diizinkan.']]);
}

$configPath = dirname(__DIR__) . '/config.local.php';
if (!is_file($configPath)) {
    apiRespond(503, ['error' => ['message' => 'API belum dikonfigurasi. Siapkan config.local.php terlebih dahulu.']]);
}

try {
    $config = require $configPath;
    $pdo = apiPdo($config);

    if ($action === 'login-ticket') {
        $firebaseUid = apiFirebaseUid($config);
        $adminQuery = $pdo->prepare(
            'SELECT id, name, email, role FROM users WHERE firebase_uid = :firebase_uid LIMIT 1',
        );
        $adminQuery->execute(['firebase_uid' => $firebaseUid]);
        $admin = $adminQuery->fetch();
        if (!is_array($admin) || ($admin['role'] ?? '') !== 'admin') {
            apiAdminGenericAuthError();
        }

        $pdo->prepare('DELETE FROM admin_login_tickets WHERE expires_at <= UTC_TIMESTAMP()')->execute();
        $pdo->prepare('DELETE FROM admin_web_sessions WHERE expires_at <= UTC_TIMESTAMP()')->execute();
        $ticket = bin2hex(random_bytes(32));
        $ticketStatement = $pdo->prepare(
            'INSERT INTO admin_login_tickets (ticket_hash, firebase_uid, expires_at)
             VALUES (:ticket_hash, :firebase_uid, DATE_ADD(UTC_TIMESTAMP(), INTERVAL 60 SECOND))',
        );
        $ticketStatement->execute([
            'ticket_hash' => hash('sha256', $ticket),
            'firebase_uid' => $firebaseUid,
        ]);
        apiRespond(200, ['data' => ['ticket' => $ticket, 'expires_in' => 60]]);
    }

    if ($action === 'redeem-ticket') {
        $payload = json_decode((string) file_get_contents('php://input'), true);
        $ticket = is_array($payload) ? strtolower(trim((string) ($payload['ticket'] ?? ''))) : '';
        if (!preg_match('/^[a-f0-9]{64}$/', $ticket)) {
            apiAdminGenericAuthError();
        }

        $pdo->beginTransaction();
        $ticketStatement = $pdo->prepare(
            'SELECT firebase_uid FROM admin_login_tickets
             WHERE ticket_hash = :ticket_hash AND expires_at > UTC_TIMESTAMP()
             LIMIT 1 FOR UPDATE',
        );
        $ticketStatement->execute(['ticket_hash' => hash('sha256', $ticket)]);
        $firebaseUid = $ticketStatement->fetchColumn();
        if (!is_string($firebaseUid) || $firebaseUid === '') {
            $pdo->rollBack();
            apiAdminGenericAuthError();
        }
        $pdo->prepare('DELETE FROM admin_login_tickets WHERE ticket_hash = :ticket_hash')
            ->execute(['ticket_hash' => hash('sha256', $ticket)]);

        $adminQuery = $pdo->prepare(
            'SELECT id, name, email, role FROM users WHERE firebase_uid = :firebase_uid LIMIT 1',
        );
        $adminQuery->execute(['firebase_uid' => $firebaseUid]);
        $admin = $adminQuery->fetch();
        if (!is_array($admin) || ($admin['role'] ?? '') !== 'admin') {
            $pdo->commit();
            apiAdminGenericAuthError();
        }

        $sessionToken = bin2hex(random_bytes(32));
        $sessionStatement = $pdo->prepare(
            'INSERT INTO admin_web_sessions (session_hash, firebase_uid, expires_at)
             VALUES (:session_hash, :firebase_uid, DATE_ADD(UTC_TIMESTAMP(), INTERVAL 8 HOUR))',
        );
        $sessionStatement->execute([
            'session_hash' => hash('sha256', $sessionToken),
            'firebase_uid' => $firebaseUid,
        ]);
        $pdo->commit();
        apiRespond(200, [
            'data' => [
                'session_token' => $sessionToken,
                'expires_in' => 28800,
                'admin' => ['name' => (string) ($admin['name'] ?? ''), 'email' => (string) ($admin['email'] ?? '')],
            ],
        ]);
    }

    if ($action === 'logout') {
        $uid = apiAdminSessionUid($pdo);
        $sessionToken = trim((string) ($_SERVER['HTTP_X_ADMIN_SESSION'] ?? ''));
        if ($uid !== null) {
            $pdo->prepare('DELETE FROM admin_web_sessions WHERE session_hash = :session_hash')
                ->execute(['session_hash' => hash('sha256', strtolower($sessionToken))]);
        }
        apiRespond(200, ['data' => ['logged_out' => true]]);
    }

    $admin = apiRequireAdmin($pdo, $config);

    if ($action === 'dashboard') {
        $boothRows = $pdo->query(
            'SELECT booth_key, study_program, capacity, created_at
             FROM admin_booths ORDER BY study_program, created_at, booth_key',
        )->fetchAll();
        $worksStatement = $pdo->query(
            'SELECT * FROM works ORDER BY created_at DESC, id DESC LIMIT 500',
        );
        $workRows = $worksStatement->fetchAll();
        $categories = [];
        foreach ($pdo->query('SELECT id, name FROM categories')->fetchAll() as $category) {
            $categories[(string) $category['id']] = (string) $category['name'];
        }
        $workTags = [];
        if ($workRows !== []) {
            $workIdPlaceholders = [];
            $workIdParameters = [];
            foreach ($workRows as $index => $workRow) {
                $placeholder = 'work_id_' . $index;
                $workIdPlaceholders[] = ':' . $placeholder;
                $workIdParameters[$placeholder] = (string) $workRow['id'];
            }
            $tagQuery = $pdo->prepare(
                'SELECT wt.work_id, t.name FROM work_tags AS wt
                 INNER JOIN tags AS t ON t.id = wt.tag_id
                 WHERE wt.work_id IN (' . implode(', ', $workIdPlaceholders) . ')
                 ORDER BY t.name',
            );
            $tagQuery->execute($workIdParameters);
            foreach ($tagQuery->fetchAll() as $tagRow) {
                $workTags[(string) $tagRow['work_id']][] = (string) $tagRow['name'];
            }
        }
        $assignmentRows = $pdo->query(
            'SELECT wb.work_id, wb.booth_key
             FROM admin_work_booths AS wb
             INNER JOIN works AS w ON CAST(w.id AS BINARY) = CAST(wb.work_id AS BINARY)',
        )->fetchAll();
        $assignments = [];
        foreach ($assignmentRows as $assignment) {
            $assignments[(string) $assignment['work_id']] = (string) $assignment['booth_key'];
        }

        $occupancyRows = $pdo->query(
            'SELECT wb.booth_key, COUNT(*) AS occupied
             FROM admin_work_booths AS wb
             INNER JOIN works AS w ON CAST(w.id AS BINARY) = CAST(wb.work_id AS BINARY)
             GROUP BY wb.booth_key',
        )->fetchAll();
        $boothCounts = [];
        foreach ($occupancyRows as $occupancy) {
            $boothCounts[(string) $occupancy['booth_key']] = (int) $occupancy['occupied'];
        }

        $roomNumbers = [];
        $roomsByProgram = [];
        $booths = [];
        foreach ($boothRows as $booth) {
            $storedProgram = (string) $booth['study_program'];
            $program = apiAdminCanonicalStudyProgram($storedProgram);
            $key = (string) $booth['booth_key'];
            if (preg_match('/-(\d+)$/', $key, $roomNumberMatch)) {
                $roomNumber = (int) $roomNumberMatch[1];
            } else {
                $roomNumber = ($roomNumbers[$program] ?? 0) + 1;
            }
            $roomNumbers[$program] = max($roomNumbers[$program] ?? 0, $roomNumber);
            $room = [
                'key' => $key,
                'study_program' => $program,
                'room_number' => $roomNumber,
                'capacity' => (int) $booth['capacity'],
                'occupied' => (int) ($boothCounts[$key] ?? 0),
                'created_at' => $booth['created_at'] ?? null,
            ];
            $booths[] = $room;
            $roomsByProgram[$program][] = $room;
        }

        $studyPrograms = [];
        $programNames = array_keys(apiAdminStudyPrograms());
        foreach (array_keys($roomsByProgram) as $programName) {
            if (!in_array($programName, $programNames, true)) {
                $programNames[] = $programName;
            }
        }
        foreach ($programNames as $programName) {
            $programRooms = $roomsByProgram[$programName] ?? [];
            $studyPrograms[] = [
                'name' => $programName,
                'booth_count' => count($programRooms),
                'capacity' => array_sum(array_column($programRooms, 'capacity')),
                'occupied' => array_sum(array_column($programRooms, 'occupied')),
                'rooms' => $programRooms,
            ];
        }

        $works = [];
        foreach ($workRows as $row) {
            $id = (string) $row['id'];
            $boothKey = $assignments[$id] ?? null;
            $owner = apiFindWorkOwner($pdo, $row);
            $works[] = [
                'id' => $id,
                'title' => (string) ($row['title'] ?? 'Karya tanpa judul'),
                'description' => (string) ($row['description'] ?? ''),
                'study_program' => (string) ($row['study_program'] ?? ''),
                'category' => $categories[(string) ($row['category_id'] ?? '')] ?? 'Lainnya',
                'status' => (string) ($row['status'] ?? 'unknown'),
                'created_at' => $row['created_at'] ?? null,
                'approved_at' => $row['approved_at'] ?? null,
                'poster_path' => $row['poster_path'] ?? null,
                'youtube_url' => $row['youtube_url'] ?? null,
                'demo_url' => $row['demo_url'] ?? null,
                'tags' => $workTags[$id] ?? [],
                'owner_name' => $owner['name'] ?? 'Pengguna',
                'owner_email' => $owner['email'] ?? '',
                'booth_key' => $boothKey,
            ];
        }

        $approvedCount = count(array_filter(
            $works,
            static fn (array $work): bool => strtolower($work['status']) === 'approved',
        ));

        apiRespond(200, [
            'data' => [
                'admin' => [
                    'name' => (string) ($admin['name'] ?? ''),
                    'email' => (string) ($admin['email'] ?? ''),
                ],
                'metrics' => [
                    'total' => count($works),
                    'approved' => $approvedCount,
                    'pending' => count($works) - $approvedCount,
                    'booth_capacity' => array_sum(array_column($booths, 'capacity')),
                    'booth_occupied' => array_sum(array_column($booths, 'occupied')),
                ],
                'study_programs' => $studyPrograms,
                'booths' => $booths,
                'works' => $works,
            ],
        ]);
    }

    if ($action === 'create-booth') {
        $payload = json_decode((string) file_get_contents('php://input'), true);
        $program = is_array($payload) ? trim((string) ($payload['study_program'] ?? '')) : '';
        $programCodes = apiAdminStudyPrograms();
        if (!array_key_exists($program, $programCodes)) {
            apiRespond(422, ['error' => ['message' => 'Pilih program studi yang tersedia.']]);
        }

        $pdo->beginTransaction();
        $lockRooms = $pdo->prepare(
            'SELECT booth_key FROM admin_booths
             WHERE study_program = :study_program
             ORDER BY created_at, booth_key FOR UPDATE',
        );
        $lockRooms->execute(['study_program' => $program]);
        $roomNumber = count($lockRooms->fetchAll()) + 1;
        $prefix = $programCodes[$program];
        $boothKey = $prefix . '-' . str_pad((string) $roomNumber, 3, '0', STR_PAD_LEFT);
        $exists = $pdo->prepare('SELECT 1 FROM admin_booths WHERE booth_key = :booth_key LIMIT 1');
        while (true) {
            $exists->execute(['booth_key' => $boothKey]);
            if ($exists->fetchColumn() === false) {
                break;
            }
            $roomNumber++;
            $boothKey = $prefix . '-' . str_pad((string) $roomNumber, 3, '0', STR_PAD_LEFT);
        }

        $insertBooth = $pdo->prepare(
            'INSERT INTO admin_booths (booth_key, study_program, capacity)
             VALUES (:booth_key, :study_program, 16)',
        );
        $insertBooth->execute(['booth_key' => $boothKey, 'study_program' => $program]);
        $pdo->commit();
        apiRespond(201, ['data' => [
            'key' => $boothKey,
            'study_program' => $program,
            'room_number' => $roomNumber,
            'capacity' => 16,
            'occupied' => 0,
        ]]);
    }

    if ($action === 'delete-booth') {
        $boothKey = trim((string) ($GLOBALS['vex_admin_booth_key'] ?? ''));
        if (!preg_match('/^[a-z0-9_-]{1,64}$/i', $boothKey)) {
            apiRespond(422, ['error' => ['message' => 'Ruang booth yang dipilih tidak valid.']]);
        }

        $pdo->beginTransaction();
        $boothStatement = $pdo->prepare(
            'SELECT booth_key, study_program FROM admin_booths WHERE booth_key = :booth_key FOR UPDATE',
        );
        $boothStatement->execute(['booth_key' => $boothKey]);
        $booth = $boothStatement->fetch();
        if (!is_array($booth)) {
            $pdo->rollBack();
            apiRespond(404, ['error' => ['message' => 'Booth tidak ditemukan atau sudah dihapus.']]);
        }

        $occupiedStatement = $pdo->prepare(
            'SELECT COUNT(*) FROM admin_work_booths AS wb
             INNER JOIN works AS w ON CAST(w.id AS BINARY) = CAST(wb.work_id AS BINARY)
             WHERE wb.booth_key = :booth_key',
        );
        $occupiedStatement->execute(['booth_key' => $boothKey]);
        $occupied = (int) $occupiedStatement->fetchColumn();
        if ($occupied > 0) {
            $pdo->rollBack();
            apiRespond(409, ['error' => [
                'message' => 'Booth masih berisi ' . $occupied . ' karya. Hapus karya tersebut terlebih dahulu sebelum menghapus booth.',
            ]]);
        }

        $pdo->prepare('DELETE FROM admin_work_booths WHERE booth_key = :booth_key')
            ->execute(['booth_key' => $boothKey]);
        $deleteStatement = $pdo->prepare('DELETE FROM admin_booths WHERE booth_key = :booth_key');
        $deleteStatement->execute(['booth_key' => $boothKey]);
        if ($deleteStatement->rowCount() !== 1) {
            $pdo->rollBack();
            apiRespond(404, ['error' => ['message' => 'Booth tidak ditemukan atau sudah dihapus.']]);
        }

        $pdo->commit();
        apiRespond(200, ['data' => [
            'key' => $boothKey,
            'study_program' => (string) $booth['study_program'],
            'deleted' => true,
        ]]);
    }

    if ($action === 'approve') {
        $workId = filter_var($GLOBALS['vex_admin_work_id'] ?? null, FILTER_VALIDATE_INT);
        $payload = json_decode((string) file_get_contents('php://input'), true);
        $boothKey = is_array($payload) ? trim((string) ($payload['booth_key'] ?? '')) : '';
        if ($workId === false || $workId === null || $workId < 1 || $boothKey === '') {
            apiRespond(422, ['error' => ['message' => 'Pilih booth untuk menyetujui karya.']]);
        }

        $pdo->beginTransaction();
        $boothStatement = $pdo->prepare(
            'SELECT booth_key, study_program, capacity FROM admin_booths WHERE booth_key = :booth_key FOR UPDATE',
        );
        $boothStatement->execute(['booth_key' => $boothKey]);
        $booth = $boothStatement->fetch();
        if (!is_array($booth)) {
            $pdo->rollBack();
            apiRespond(404, ['error' => ['message' => 'Booth tidak ditemukan. Jalankan SQL setup booth terlebih dahulu.']]);
        }

        $workStatement = $pdo->prepare(
            'SELECT id, study_program, status FROM works WHERE id = :id LIMIT 1 FOR UPDATE',
        );
        $workStatement->execute(['id' => $workId]);
        $work = $workStatement->fetch();
        if (!is_array($work)) {
            $pdo->rollBack();
            apiRespond(404, ['error' => ['message' => 'Karya sudah tidak ditemukan.']]);
        }
        if (!apiStudyProgramsMatch((string) $work['study_program'], (string) $booth['study_program'])) {
            $pdo->rollBack();
            apiRespond(422, ['error' => ['message' => 'Karya hanya dapat ditempatkan di booth program studi pengunggah.']]);
        }

        $currentAssignment = $pdo->prepare(
            'SELECT booth_key FROM admin_work_booths WHERE work_id = :work_id LIMIT 1',
        );
        $currentAssignment->execute(['work_id' => (string) $workId]);
        $previousBooth = $currentAssignment->fetchColumn();
        $countStatement = $pdo->prepare(
            "SELECT COUNT(*) FROM admin_work_booths AS wb
             INNER JOIN works AS w ON CAST(w.id AS BINARY) = CAST(wb.work_id AS BINARY)
             WHERE wb.booth_key = :booth_key",
        );
        $countStatement->execute(['booth_key' => $boothKey]);
        $occupied = (int) $countStatement->fetchColumn();
        $capacity = (int) $booth['capacity'];
        if ((string) $previousBooth !== $boothKey && $occupied >= $capacity) {
            $pdo->rollBack();
            apiRespond(409, [
                'error' => ['message' => 'Booth sudah penuh (' . $occupied . '/' . $capacity . '). Pilih slot setelah kapasitas tersedia.'],
            ]);
        }

        $pdo->prepare(
            "UPDATE works SET status = 'approved', approved_at = COALESCE(approved_at, CURRENT_TIMESTAMP) WHERE id = :id",
        )->execute(['id' => $workId]);
        $assignment = $pdo->prepare(
            'INSERT INTO admin_work_booths (work_id, booth_key, assigned_by, assigned_at)
             VALUES (:work_id, :booth_key, :assigned_by, CURRENT_TIMESTAMP)
             ON DUPLICATE KEY UPDATE booth_key = VALUES(booth_key), assigned_by = VALUES(assigned_by), assigned_at = VALUES(assigned_at)',
        );
        $assignment->execute([
            'work_id' => (string) $workId,
            'booth_key' => $boothKey,
            'assigned_by' => (int) $admin['id'],
        ]);
        $pdo->commit();

        apiRespond(200, [
            'data' => [
                'id' => (string) $workId,
                'status' => 'approved',
                'booth_key' => $boothKey,
                'booth' => (string) $booth['study_program'],
            ],
        ]);
    }

    apiRespond(404, ['error' => ['message' => 'Rute admin tidak ditemukan.']]);
} catch (Throwable $error) {
    if (isset($pdo) && $pdo instanceof PDO && $pdo->inTransaction()) {
        $pdo->rollBack();
    }
    error_log('V-EduMatch admin API error: ' . $error->getMessage());
    apiRespond(500, ['error' => ['message' => 'Permintaan admin gagal. Pastikan SQL booth sudah dijalankan dan hak akses API tersedia.']]);
}

function apiFindWorkOwner(PDO $pdo, array $work): array
{
    foreach (['user_id', 'owner_id', 'created_by', 'uploaded_by'] as $column) {
        if (isset($work[$column]) && is_numeric($work[$column])) {
            $statement = $pdo->prepare('SELECT name, email FROM users WHERE id = :id LIMIT 1');
            $statement->execute(['id' => (int) $work[$column]]);
            $owner = $statement->fetch();
            if (is_array($owner)) return $owner;
        }
    }
    foreach (['firebase_uid', 'owner_firebase_uid', 'user_firebase_uid'] as $column) {
        if (isset($work[$column]) && (string) $work[$column] !== '') {
            $statement = $pdo->prepare('SELECT name, email FROM users WHERE firebase_uid = :uid LIMIT 1');
            $statement->execute(['uid' => (string) $work[$column]]);
            $owner = $statement->fetch();
            if (is_array($owner)) return $owner;
        }
    }
    return [];
}

function apiAdminStudyPrograms(): array
{
    return [
        'Teknologi Rekayasa Perangkat Lunak' => 'trpl',
        'Teknik Informatika' => 'ti',
        'Teknologi Rekayasa Multimedia' => 'trm',
        'Rekayasa Keamanan Siber' => 'rks',
        'Animasi' => 'animasi',
        'Teknologi Permainan' => 'permainan',
        'Teknologi Geomatika' => 'geomatika',
    ];
}

function apiAdminCanonicalStudyProgram(string $program): string
{
    foreach (array_keys(apiAdminStudyPrograms()) as $knownProgram) {
        if (apiStudyProgramsMatch($program, $knownProgram)) {
            return $knownProgram;
        }
    }
    return trim($program);
}

function apiStudyProgramsMatch(string $workProgram, string $boothProgram): bool
{
    $normalize = static fn (string $value): string => strtolower(trim((string) preg_replace('/\s+/', ' ', $value)));
    $left = $normalize($workProgram);
    $right = $normalize($boothProgram);
    if ($left === $right) return true;
    $trplNames = [
        'teknologi rekayasa perangkat lunak',
        'teknik rekayasa perangkat lunak',
        'trpl',
    ];
    return in_array($left, $trplNames, true) && in_array($right, $trplNames, true);
}
