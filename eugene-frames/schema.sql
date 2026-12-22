-- Eugene Frames: database tables.
-- Importing this file is optional: the resource creates these tables on its first start.

CREATE TABLE IF NOT EXISTS `eugene_frames` (
    `id` INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    `owner` VARCHAR(64) NOT NULL,
    `size` VARCHAR(24) NOT NULL,
    `model` VARCHAR(48) NOT NULL,
    `x` DOUBLE NOT NULL, `y` DOUBLE NOT NULL, `z` DOUBLE NOT NULL,
    `rx` DOUBLE NOT NULL, `ry` DOUBLE NOT NULL, `rz` DOUBLE NOT NULL,
    `bucket` INT NOT NULL DEFAULT 0,
    `photo_url` VARCHAR(512) DEFAULT NULL,
    `photo_transform` JSON DEFAULT NULL,
    `frame_color` CHAR(7) DEFAULT NULL,
    `frame_glow` VARCHAR(8) DEFAULT NULL,
    `created_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    `updated_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    INDEX `idx_bucket` (`bucket`),
    INDEX `idx_owner` (`owner`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `eugene_frames_gallery` (
    `id` INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    `owner` VARCHAR(64) NOT NULL,
    `url` VARCHAR(512) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NOT NULL,
    `created_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    `last_used` TIMESTAMP NULL DEFAULT NULL,
    INDEX `idx_owner` (`owner`),
    UNIQUE KEY `uq_owner_url` (`owner`, `url`(255))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS `eugene_frames_schema_version` (
    `id` INT PRIMARY KEY DEFAULT 1,
    `version` INT NOT NULL,
    `applied_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    CHECK (`id` = 1)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
