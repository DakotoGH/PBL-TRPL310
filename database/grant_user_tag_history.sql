-- Run once in phpMyAdmin while logged in as a MySQL administrator.
USE `virtual_exhibition`;

CREATE TABLE IF NOT EXISTS `user_tag_history` (
  `firebase_uid` VARCHAR(128)
    CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NOT NULL,
  `tag_name` VARCHAR(100) NOT NULL,
  `last_used_at` TIMESTAMP(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
  `use_count` INT UNSIGNED NOT NULL DEFAULT 1,
  PRIMARY KEY (`firebase_uid`, `tag_name`),
  KEY `idx_user_tag_history_recent` (`firebase_uid`, `last_used_at`)
) ENGINE=InnoDB
  DEFAULT CHARSET=utf8mb4
  COLLATE=utf8mb4_unicode_ci;

-- Preserve ordering when multiple tags are applied in a single action.
ALTER TABLE `user_tag_history`
  MODIFY `last_used_at` TIMESTAMP(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6);

-- The API account can access this history table, but cannot modify works.
GRANT SELECT, INSERT, UPDATE
  ON `virtual_exhibition`.`user_tag_history`
  TO 'vex_catalog'@'localhost';
