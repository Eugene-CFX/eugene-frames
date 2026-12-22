Schema = {
    version = 3,
}

local tables = {
    [[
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
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]],
    [[
        CREATE TABLE IF NOT EXISTS `eugene_frames_gallery` (
            `id` INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
            `owner` VARCHAR(64) NOT NULL,
            `url` VARCHAR(512) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NOT NULL,
            `created_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
            `last_used` TIMESTAMP NULL DEFAULT NULL,
            INDEX `idx_owner` (`owner`),
            UNIQUE KEY `uq_owner_url` (`owner`, `url`(255))
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]],
    [[
        CREATE TABLE IF NOT EXISTS `eugene_frames_schema_version` (
            `id` INT PRIMARY KEY DEFAULT 1,
            `version` INT NOT NULL,
            `applied_at` TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            CHECK (`id` = 1)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]],
}

---@param column string
---@return table?
local function describeColumn(column)
    return MySQL.single.await([[
        SELECT `CHARACTER_MAXIMUM_LENGTH` AS `length` FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'eugene_frames' AND COLUMN_NAME = ?
    ]], { column })
end

---@return string[]
local function repairFramesTable()
    local repairs = {}
    local size = describeColumn('size')

    if size and (tonumber(size.length) or 0) < 24 then
        MySQL.query.await('ALTER TABLE `eugene_frames` MODIFY `size` VARCHAR(24) NOT NULL')
        repairs[#repairs + 1] = 'size widened to VARCHAR(24)'
    end

    if not describeColumn('frame_color') then
        MySQL.query.await('ALTER TABLE `eugene_frames` ADD COLUMN `frame_color` CHAR(7) DEFAULT NULL AFTER `photo_transform`')
        repairs[#repairs + 1] = 'frame_color added'
    end

    if not describeColumn('frame_glow') then
        MySQL.query.await('ALTER TABLE `eugene_frames` ADD COLUMN `frame_glow` VARCHAR(8) DEFAULT NULL AFTER `frame_color`')
        repairs[#repairs + 1] = 'frame_glow added'
    end

    return repairs
end

local function migrateGallery()
    MySQL.query.await('ALTER TABLE `eugene_frames_gallery` MODIFY `url` VARCHAR(512) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NOT NULL')
end

---@return boolean
function Schema.Run()
    for index = 1, #tables do
        local created, failure = pcall(MySQL.query.await, tables[index])
        if not created then
            lib.print.error(('could not create table %d: %s'):format(index, tostring(failure)))
            return false
        end
    end

    local current = tonumber(MySQL.scalar.await('SELECT `version` FROM `eugene_frames_schema_version` WHERE `id` = 1'))

    if current and current > Schema.version then
        lib.print.warn(('the database is at schema v%d, newer than this resource (v%d). Nothing was changed'):format(current, Schema.version))
        return true
    end

    if not current or current < 2 then
        migrateGallery()
    end

    local repairs = repairFramesTable()
    if #repairs > 0 then
        lib.print.info(('schema repaired: %s'):format(table.concat(repairs, ', ')))
    end

    MySQL.query.await('INSERT INTO `eugene_frames_schema_version` (`id`, `version`) VALUES (1, ?) ON DUPLICATE KEY UPDATE `version` = VALUES(`version`)', { Schema.version })
    return true
end
