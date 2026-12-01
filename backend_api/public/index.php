<?php

declare(strict_types=1);

header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Methods: GET, OPTIONS');
header('Access-Control-Allow-Headers: Accept, Content-Type');
header('Cache-Control: no-store, max-age=0');
header('Content-Type: application/json; charset=utf-8');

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

if (($_SERVER['REQUEST_METHOD'] ?? 'GET') !== 'GET') {
    header('Allow: GET, OPTIONS');
    respond(405, ['error' => ['message' => 'Method not allowed.']]);
}

$configPath = dirname(__DIR__) . '/config.local.php';
if (!is_file($configPath)) {
    respond(503, [
        'error' => [
            'message' => 'API belum dikonfigurasi. Buat config.local.php dari config.example.php.',
        ],
    ]);
}

try {
    $config = require $configPath;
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

    $conditions = [];
    $parameters = [];

    $query = trim((string) ($_GET['q'] ?? ''));
    if ($query !== '') {
        $conditions[] = "CONCAT_WS(' ', title, description, study_program,
            category_name, COALESCE(tags, '')) LIKE :search_query";
        $parameters['search_query'] = '%' . $query . '%';
    }

    $category = trim((string) ($_GET['category'] ?? ''));
    $categoryAliases = [
        'IoT & Hardware' => 'Internet of Things',
        'AI & Data' => 'Data Science',
        'Mobile App' => 'Mobile Development',
    ];
    if ($category !== '' && $category !== 'Semua') {
        $conditions[] = 'category_name = :category_name';
        $parameters['category_name'] = $categoryAliases[$category] ?? $category;
    }

    $year = filter_var($_GET['year'] ?? null, FILTER_VALIDATE_INT);
    if ($year !== false && $year !== null && $year >= 2025) {
        $conditions[] = 'exhibition_year = :exhibition_year';
        $parameters['exhibition_year'] = $year;
    }

    $studyProgram = trim((string) ($_GET['study_program'] ?? ''));
    $programAliases = [
        'Teknologi Rekayasa Perangkat Lunak' => [
            'Teknologi Rekayasa Perangkat Lunak',
            'Teknik Rekayasa Perangkat Lunak',
            'TRPL',
        ],
    ];
    if ($studyProgram !== '') {
        $programNames = $programAliases[$studyProgram] ?? [$studyProgram];
        $programPlaceholders = [];
        foreach ($programNames as $index => $programName) {
            $placeholder = 'study_program_' . $index;
            $programPlaceholders[] = ':' . $placeholder;
            $parameters[$placeholder] = $programName;
        }
        $conditions[] = 'study_program IN (' . implode(', ', $programPlaceholders) . ')';
    }

    $rawTags = trim((string) ($_GET['tags'] ?? ''));
    $selectedTags = $rawTags === ''
        ? []
        : array_values(array_unique(array_filter(array_map('trim', explode(',', $rawTags)))));
    if ($selectedTags !== []) {
        $tagConditions = [];
        foreach ($selectedTags as $index => $tag) {
            $placeholder = 'selected_tag_' . $index;
            $tagConditions[] = "LOCATE(CONCAT('||', :$placeholder, '||'),
                CONCAT('||', COALESCE(tags, ''), '||')) > 0";
            $parameters[$placeholder] = $tag;
        }
        // Multiple tags are alternatives within the same filter group.
        $conditions[] = '(' . implode(' OR ', $tagConditions) . ')';
    }

    $sql = 'SELECT id, title, description, study_program, category_name,
                   exhibition_year, poster_path, youtube_url, demo_url,
                   approved_at, tags
            FROM v_app_home_works'
        . ($conditions === [] ? '' : ' WHERE ' . implode(' AND ', $conditions))
        . ' ORDER BY approved_at DESC, id DESC LIMIT 100';
    $statement = $pdo->prepare($sql);
    $statement->execute($parameters);

    $works = array_map(static function (array $row): array {
        $tagNames = trim((string) ($row['tags'] ?? ''));

        return [
            'id' => (int) $row['id'],
            'title' => (string) $row['title'],
            'description' => (string) $row['description'],
            'study_program' => (string) $row['study_program'],
            'category' => (string) ($row['category_name'] ?? 'Lainnya'),
            'year' => (int) ($row['exhibition_year'] ?? 0),
            'tags' => $tagNames === '' ? [] : explode('||', $tagNames),
            'poster_url' => $row['poster_path'],
            'youtube_url' => $row['youtube_url'],
            'demo_url' => $row['demo_url'],
        ];
    }, $statement->fetchAll());

    respond(200, [
        'data' => $works,
        'meta' => ['updated_at' => gmdate(DATE_ATOM)],
    ]);
} catch (Throwable $error) {
    error_log('V-EduMatch works API error: ' . $error->getMessage());
    respond(500, ['error' => ['message' => 'Could not load works right now.']]);
}
