-- Jalankan di database virtual_exhibition sebagai admin MySQL.
-- Booth dibuat manual per program studi; kapasitas setiap booth 16 karya.
USE `virtual_exhibition`;

CREATE TABLE IF NOT EXISTS `admin_booths` (
  `booth_key` VARCHAR(64) NOT NULL,
  `study_program` VARCHAR(120) NOT NULL,
  `capacity` SMALLINT UNSIGNED NOT NULL DEFAULT 16,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`booth_key`),
  KEY `idx_admin_booths_program_created` (`study_program`, `created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `admin_work_booths` (
  `work_id` VARCHAR(64) NOT NULL,
  `booth_key` VARCHAR(64) NOT NULL,
  `assigned_by` BIGINT UNSIGNED NULL,
  `assigned_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`work_id`),
  KEY `idx_admin_work_booths_booth` (`booth_key`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Migrasi dari versi awal yang membatasi satu booth per program studi.
SET @admin_booth_schema_sql = IF(
  (SELECT COUNT(*) FROM INFORMATION_SCHEMA.STATISTICS
   WHERE TABLE_SCHEMA = DATABASE()
     AND TABLE_NAME = 'admin_booths'
     AND INDEX_NAME = 'uq_admin_booths_study_program') > 0,
  'ALTER TABLE `admin_booths` DROP INDEX `uq_admin_booths_study_program`',
  'SELECT 1'
);
PREPARE admin_booth_schema_stmt FROM @admin_booth_schema_sql;
EXECUTE admin_booth_schema_stmt;
DEALLOCATE PREPARE admin_booth_schema_stmt;

SET @admin_booth_schema_sql = IF(
  (SELECT COUNT(*) FROM INFORMATION_SCHEMA.STATISTICS
   WHERE TABLE_SCHEMA = DATABASE()
     AND TABLE_NAME = 'admin_booths'
     AND INDEX_NAME = 'idx_admin_booths_program_created') = 0,
  'ALTER TABLE `admin_booths` ADD INDEX `idx_admin_booths_program_created` (`study_program`, `created_at`)',
  'SELECT 1'
);
PREPARE admin_booth_schema_stmt FROM @admin_booth_schema_sql;
EXECUTE admin_booth_schema_stmt;
DEALLOCATE PREPARE admin_booth_schema_stmt;

-- Bersihkan booth contoh lama yang belum pernah dipakai.
-- Booth yang sudah memiliki penempatan karya tetap dipertahankan.
DELETE booth
FROM `admin_booths` AS booth
LEFT JOIN `admin_work_booths` AS assignment ON assignment.`booth_key` = booth.`booth_key`
WHERE booth.`booth_key` IN ('trpl', 'ti', 'trm', 'rks', 'animasi', 'permainan', 'geomatika')
  AND assignment.`booth_key` IS NULL;

CREATE TABLE IF NOT EXISTS `admin_login_tickets` (
  `ticket_hash` CHAR(64) NOT NULL,
  `firebase_uid` VARCHAR(128) NOT NULL,
  `expires_at` DATETIME NOT NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`ticket_hash`),
  KEY `idx_admin_login_tickets_expiry` (`expires_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `admin_web_sessions` (
  `session_hash` CHAR(64) NOT NULL,
  `firebase_uid` VARCHAR(128) NOT NULL,
  `expires_at` DATETIME NOT NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`session_hash`),
  KEY `idx_admin_web_sessions_expiry` (`expires_at`),
  KEY `idx_admin_web_sessions_user` (`firebase_uid`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Hak minimum yang diperlukan website admin untuk membaca antrean,
-- menyetujui karya, dan mengelola penempatan booth.
GRANT SELECT, UPDATE, DELETE ON `virtual_exhibition`.`works` TO 'vex_catalog'@'localhost';
GRANT SELECT ON `virtual_exhibition`.`users` TO 'vex_catalog'@'localhost';
GRANT SELECT, INSERT ON `virtual_exhibition`.`notifications` TO 'vex_catalog'@'localhost';
GRANT SELECT ON `virtual_exhibition`.`categories` TO 'vex_catalog'@'localhost';
GRANT SELECT ON `virtual_exhibition`.`tags` TO 'vex_catalog'@'localhost';
GRANT SELECT ON `virtual_exhibition`.`work_tags` TO 'vex_catalog'@'localhost';
GRANT SELECT ON `virtual_exhibition`.`exhibitions` TO 'vex_catalog'@'localhost';
GRANT SELECT, INSERT, UPDATE, DELETE ON `virtual_exhibition`.`admin_booths` TO 'vex_catalog'@'localhost';
GRANT SELECT, INSERT, UPDATE, DELETE ON `virtual_exhibition`.`admin_work_booths` TO 'vex_catalog'@'localhost';
GRANT SELECT, INSERT, DELETE ON `virtual_exhibition`.`admin_login_tickets` TO 'vex_catalog'@'localhost';
GRANT SELECT, INSERT, DELETE ON `virtual_exhibition`.`admin_web_sessions` TO 'vex_catalog'@'localhost';
