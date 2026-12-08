<?php

declare(strict_types=1);

function apiRespond(int $status, array $body): never
{
    http_response_code($status);
    echo json_encode($body, JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE);
    exit;
}

function apiFirebaseUid(array $config): string
{
    $apiKey = trim((string) ($config['firebase_web_api_key'] ?? ''));
    if ($apiKey === '') {
        apiRespond(503, ['error' => ['message' => 'API Firebase belum dikonfigurasi.']]);
    }

    $authorization = (string) ($_SERVER['HTTP_AUTHORIZATION'] ?? '');
    if (!preg_match('/^Bearer\s+(\S+)$/i', trim($authorization), $matches)) {
        apiRespond(401, ['error' => ['message' => 'Silakan masuk terlebih dahulu.']]);
    }
    $url = 'https://identitytoolkit.googleapis.com/v1/accounts:lookup?key='
        . rawurlencode($apiKey);
    $payload = json_encode(['idToken' => $matches[1]]);
    $status = 0;
    $responseBody = false;

    if (function_exists('curl_init')) {
        $curl = curl_init($url);
        curl_setopt_array($curl, [
            CURLOPT_POST => true,
            CURLOPT_RETURNTRANSFER => true,
            CURLOPT_HTTPHEADER => ['Content-Type: application/json'],
            CURLOPT_POSTFIELDS => $payload,
            CURLOPT_CONNECTTIMEOUT => 5,
            CURLOPT_TIMEOUT => 10,
        ]);
        $responseBody = curl_exec($curl);
        $status = (int) curl_getinfo($curl, CURLINFO_RESPONSE_CODE);
        $curlError = curl_errno($curl);
        curl_close($curl);
        if ($responseBody === false || $curlError !== 0) {
            apiRespond(503, ['error' => ['message' => 'Sesi Firebase belum bisa diverifikasi.']]);
        }
    } elseif (filter_var(ini_get('allow_url_fopen'), FILTER_VALIDATE_BOOLEAN)) {
        $context = stream_context_create([
            'http' => [
                'method' => 'POST',
                'header' => "Content-Type: application/json\r\n",
                'content' => $payload,
                'timeout' => 10,
                'ignore_errors' => true,
            ],
            'ssl' => [
                'verify_peer' => true,
                'verify_peer_name' => true,
            ],
        ]);
        $responseBody = @file_get_contents($url, false, $context);
        foreach ($http_response_header ?? [] as $headerLine) {
            if (preg_match('/^HTTP\/\S+\s+(\d{3})\b/', $headerLine, $statusMatch)) {
                $status = (int) $statusMatch[1];
            }
        }
        if ($responseBody === false) {
            apiRespond(503, ['error' => ['message' => 'Sesi Firebase belum bisa diverifikasi.']]);
        }
    } else {
        apiRespond(503, ['error' => ['message' => 'Verifikasi sesi Firebase belum tersedia.']]);
    }

    $response = json_decode($responseBody, true);
    $user = $response['users'][0] ?? null;
    $uid = is_array($user) ? ($user['localId'] ?? null) : null;
    $providers = is_array($user) ? ($user['providerUserInfo'] ?? []) : [];
    if (
        $status !== 200
        || !is_string($uid)
        || $uid === ''
        || !is_array($providers)
        || $providers === []
        || ($user['disabled'] ?? false) === true
    ) {
        apiRespond(401, ['error' => ['message' => 'Sesi login tidak valid. Silakan masuk kembali.']]);
    }

    return $uid;
}

function apiPdo(array $config): PDO
{
    return new PDO(
        $config['dsn'],
        $config['username'],
        $config['password'],
        [
            PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
            PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
            PDO::ATTR_EMULATE_PREPARES => false,
        ],
    );
}

function apiNotificationColumns(PDO $pdo): array
{
    $statement = $pdo->query(
        'SELECT COLUMN_NAME, IS_NULLABLE, COLUMN_DEFAULT, EXTRA, DATA_TYPE, COLUMN_TYPE
         FROM INFORMATION_SCHEMA.COLUMNS
         WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = \'notifications\'
         ORDER BY ORDINAL_POSITION',
    );

    $columns = [];
    foreach ($statement->fetchAll() as $column) {
        $columns[(string) $column['COLUMN_NAME']] = $column;
    }
    return $columns;
}

function apiInsertWorkRemovalNotification(
    PDO $pdo,
    array $columns,
    int $recipientId,
    string $recipientUid,
    int $actorId,
    string $workTitle,
    string $reason,
): void {
    $message = 'Karya “' . $workTitle . '” telah dihapus oleh admin. Alasan: ' . $reason;
    $values = [];
    $createdAt = ['created_at', 'sent_at', 'notification_date'];
    $recipientIdColumns = [
        'user_id', 'recipient_id', 'target_user_id', 'receiver_id', 'owner_id', 'to_user_id',
    ];
    $recipientUidColumns = ['firebase_uid', 'recipient_uid', 'target_uid'];
    $messageColumns = ['message', 'body', 'content', 'description', 'text'];
    $titleColumns = ['title', 'subject'];
    $typeColumns = ['type', 'notification_type', 'kind'];
    $workIdColumns = ['work_id', 'related_work_id', 'reference_id'];
    $actorColumns = ['actor_id', 'admin_id', 'sender_id'];

    foreach ($columns as $name => $meta) {
        if (in_array($name, $recipientIdColumns, true)) {
            $values[$name] = $recipientId;
        } elseif (in_array($name, $recipientUidColumns, true)) {
            $values[$name] = $recipientUid;
        } elseif (in_array($name, $messageColumns, true)) {
            $values[$name] = $message;
        } elseif (in_array($name, ['data', 'payload', 'metadata'], true)) {
            $values[$name] = json_encode(
                ['event' => 'work_deleted', 'work_title' => $workTitle, 'reason' => $reason],
                JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE,
            );
        } elseif (in_array($name, $titleColumns, true)) {
            $values[$name] = 'Karya dihapus oleh Admin';
        } elseif (in_array($name, $typeColumns, true)) {
            $columnType = (string) ($meta['COLUMN_TYPE'] ?? '');
            $values[$name] = 'work_deleted';
            if (str_starts_with(strtolower($columnType), 'enum(')) {
                preg_match_all("/'((?:[^'\\\\]|\\\\.)*)'/", $columnType, $choices);
                $allowed = array_map(
                    static fn (string $value): string => stripcslashes($value),
                    $choices[1] ?? [],
                );
                foreach (
                    ['work_deleted', 'work_removed', 'work_rejected', 'system', 'general', 'info']
                    as $candidate
                ) {
                    if (in_array($candidate, $allowed, true)) {
                        $values[$name] = $candidate;
                        break;
                    }
                }
                if (!in_array($values[$name], $allowed, true)) {
                    if ($meta['IS_NULLABLE'] === 'YES' || $meta['COLUMN_DEFAULT'] !== null) {
                        unset($values[$name]);
                        continue;
                    }
                    throw new RuntimeException('Notifications enum type has no supported value.');
                }
            }
        } elseif (in_array($name, $workIdColumns, true)) {
            if ($meta['IS_NULLABLE'] === 'YES') {
                $values[$name] = null;
            } elseif ($meta['COLUMN_DEFAULT'] === null) {
                throw new RuntimeException(
                    'Notification requires a work reference after permanent deletion: ' . $name,
                );
            }
        } elseif (in_array($name, $actorColumns, true)) {
            $values[$name] = $actorId;
        } elseif (in_array($name, ['is_read', 'read_status'], true)) {
            $values[$name] = 0;
        } elseif ($name === 'status') {
            $columnType = (string) ($meta['COLUMN_TYPE'] ?? '');
            $values[$name] = 'unread';
            if (str_starts_with(strtolower($columnType), 'enum(')) {
                preg_match_all("/'((?:[^'\\\\]|\\\\.)*)'/", $columnType, $choices);
                $allowed = array_map(
                    static fn (string $value): string => stripcslashes($value),
                    $choices[1] ?? [],
                );
                foreach (['unread', 'new', 'pending', 'unseen'] as $candidate) {
                    if (in_array($candidate, $allowed, true)) {
                        $values[$name] = $candidate;
                        break;
                    }
                }
                if (!in_array($values[$name], $allowed, true)) {
                    if ($meta['IS_NULLABLE'] === 'YES' || $meta['COLUMN_DEFAULT'] !== null) {
                        unset($values[$name]);
                        continue;
                    }
                    throw new RuntimeException('Notifications status enum has no supported value.');
                }
            }
        } elseif (in_array($name, $createdAt, true)) {
            $values[$name] = new DateTimeImmutable();
        } elseif (
            $meta['IS_NULLABLE'] === 'NO'
            && $meta['COLUMN_DEFAULT'] === null
            && !str_contains((string) $meta['EXTRA'], 'auto_increment')
        ) {
            throw new RuntimeException('Unsupported required notifications column: ' . $name);
        }
    }

    if (
        !array_intersect(array_keys($values), $recipientIdColumns)
        && !array_intersect(array_keys($values), $recipientUidColumns)
    ) {
        throw new RuntimeException('Notifications table has no supported recipient column.');
    }
    if (
        !array_intersect(array_keys($values), $messageColumns)
        && !array_intersect(array_keys($values), ['data', 'payload', 'metadata'])
    ) {
        throw new RuntimeException('Notifications table has no supported message column.');
    }

    $names = array_keys($values);
    $quotedNames = array_map(static fn (string $name): string => '`' . $name . '`', $names);
    $placeholders = array_map(static fn (int $index): string => ':v' . $index, array_keys($names));
    $statement = $pdo->prepare(
        'INSERT INTO `notifications` (' . implode(', ', $quotedNames) . ')
         VALUES (' . implode(', ', $placeholders) . ')',
    );
    $parameters = [];
    foreach ($names as $index => $name) {
        $parameters['v' . $index] = $values[$name] instanceof DateTimeInterface
            ? $values[$name]->format('Y-m-d H:i:s')
            : $values[$name];
    }
    $statement->execute($parameters);
}

