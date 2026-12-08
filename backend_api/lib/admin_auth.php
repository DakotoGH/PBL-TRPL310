<?php

declare(strict_types=1);

function apiAdminGenericAuthError(): never
{
    apiRespond(401, ['error' => ['message' => 'Email atau kata sandi salah.']]);
}

function apiAdminSessionUid(PDO $pdo): ?string
{
    $token = trim((string) ($_SERVER['HTTP_X_ADMIN_SESSION'] ?? ''));
    if ($token === '') {
        return null;
    }
    if (!preg_match('/^[a-f0-9]{64}$/i', $token)) {
        apiAdminGenericAuthError();
    }

    $statement = $pdo->prepare(
        'SELECT firebase_uid FROM admin_web_sessions
         WHERE session_hash = :session_hash AND expires_at > UTC_TIMESTAMP() LIMIT 1',
    );
    $statement->execute(['session_hash' => hash('sha256', strtolower($token))]);
    $uid = $statement->fetchColumn();
    if (!is_string($uid) || $uid === '') {
        apiAdminGenericAuthError();
    }
    return $uid;
}

function apiAdminAuthenticatedUid(PDO $pdo, array $config): string
{
    $sessionUid = apiAdminSessionUid($pdo);
    return $sessionUid ?? apiFirebaseUid($config);
}

function apiRequireAdmin(PDO $pdo, array $config): array
{
    $uid = apiAdminAuthenticatedUid($pdo, $config);
    $statement = $pdo->prepare(
        'SELECT id, name, email, role FROM users WHERE firebase_uid = :firebase_uid LIMIT 1',
    );
    $statement->execute(['firebase_uid' => $uid]);
    $admin = $statement->fetch();
    if (!is_array($admin) || ($admin['role'] ?? '') !== 'admin') {
        apiAdminGenericAuthError();
    }
    return $admin;
}

