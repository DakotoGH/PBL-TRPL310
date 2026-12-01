-- Public, read-only feed for the Flutter home screen.
-- Import this after virtual_exhibition.sql and the vex_catalog account setup.
USE `virtual_exhibition`;

CREATE OR REPLACE ALGORITHM=UNDEFINED
SQL SECURITY DEFINER
VIEW `v_app_home_works` AS
SELECT
  w.`id`,
  w.`title`,
  w.`description`,
  w.`study_program`,
  c.`name` AS `category_name`,
  COALESCE(e.`exhibition_year`, YEAR(w.`approved_at`), YEAR(w.`created_at`)) AS `exhibition_year`,
  w.`poster_path`,
  w.`youtube_url`,
  w.`demo_url`,
  w.`approved_at`,
  GROUP_CONCAT(DISTINCT t.`name` ORDER BY t.`name` SEPARATOR '||') AS `tags`
FROM `works` AS w
LEFT JOIN `categories` AS c ON c.`id` = w.`category_id`
LEFT JOIN `exhibitions` AS e ON e.`id` = w.`exhibition_id`
LEFT JOIN `work_tags` AS wt ON wt.`work_id` = w.`id`
LEFT JOIN `tags` AS t ON t.`id` = wt.`tag_id`
WHERE w.`status` = 'approved'
GROUP BY
  w.`id`, w.`title`, w.`description`, w.`study_program`, c.`name`,
  e.`exhibition_year`, w.`approved_at`, w.`created_at`, w.`poster_path`,
  w.`youtube_url`, w.`demo_url`;

-- Keep the API account read-only and limit it to approved public work fields.
GRANT SELECT ON `virtual_exhibition`.`v_app_home_works` TO 'vex_catalog'@'localhost';
