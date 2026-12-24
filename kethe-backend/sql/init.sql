SET NAMES utf8mb4;
SET FOREIGN_KEY_CHECKS = 0;
DROP TABLE IF EXISTS `transactions`;
DROP TABLE IF EXISTS `ledgers`;
DROP TABLE IF EXISTS `expense_projects`;
DROP TABLE IF EXISTS `members`;
DROP TABLE IF EXISTS `accounts`;
DROP TABLE IF EXISTS `categories`;
DROP VIEW IF EXISTS category_icon_resources;
DROP TABLE IF EXISTS account_icon_rules;
DROP TABLE IF EXISTS icon_scene_options;
DROP TABLE IF EXISTS icon_resources;
DROP TABLE IF EXISTS `category_icons`;
DROP TABLE IF EXISTS `projects`;
DROP TABLE IF EXISTS `email_verification_codes`;
DROP TABLE IF EXISTS `feedbacks`;
DROP TABLE IF EXISTS auth_passkey_challenges;
DROP TABLE IF EXISTS auth_passkeys;
DROP TABLE IF EXISTS `auth_sessions`;
DROP TABLE IF EXISTS `users`;
SET FOREIGN_KEY_CHECKS = 1;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `users` (
  `createdAt` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updatedAt` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  `id` int NOT NULL AUTO_INCREMENT COMMENT 'Unique identifier',
  `username` varchar(50) NOT NULL,
  `nickname` varchar(50) NOT NULL,
  `password` varchar(255) NOT NULL COMMENT 'Hashed password',
  `deletedAt` timestamp NULL DEFAULT NULL COMMENT '删除时间',
  `avatar` varchar(255) DEFAULT NULL COMMENT '头像URL',
  `isEnabled` tinyint NOT NULL DEFAULT '1' COMMENT '启用/禁用',
  `isSystemDefault` tinyint NOT NULL DEFAULT '0' COMMENT '系统默认',
  `email` varchar(255) NOT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_user_username` (`username`),
  UNIQUE KEY `uk_user_email` (`email`)
) ENGINE=InnoDB AUTO_INCREMENT=14 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

CREATE TABLE auth_sessions (
  id CHAR(36) NOT NULL,
  user_id INT NOT NULL,
  refresh_jti CHAR(36) NOT NULL,
  device_label VARCHAR(64) NOT NULL,
  created_at DATETIME NOT NULL,
  last_active_at DATETIME NOT NULL,
  expires_at DATETIME NOT NULL,
  revoked_at DATETIME NULL DEFAULT NULL,
  PRIMARY KEY (id),
  KEY idx_auth_sessions_user_active (user_id, revoked_at, expires_at),
  CONSTRAINT fk_auth_sessions_user FOREIGN KEY (user_id) REFERENCES users(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE auth_passkeys (
  id CHAR(36) NOT NULL PRIMARY KEY,
  user_id INT NOT NULL,
  user_handle VARCHAR(64) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  credential_id VARCHAR(1400) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  public_key TEXT NOT NULL,
  sign_count INT UNSIGNED NOT NULL,
  name VARCHAR(40) NOT NULL,
  created_at DATETIME NOT NULL,
  last_used_at DATETIME NULL,
  UNIQUE KEY uk_passkey_credential (credential_id),
  KEY idx_passkey_user (user_id),
  CONSTRAINT fk_passkey_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE auth_passkey_challenges (
  challenge VARCHAR(128) CHARACTER SET ascii COLLATE ascii_bin NOT NULL PRIMARY KEY,
  scope VARCHAR(100) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  user_handle VARCHAR(64) CHARACTER SET ascii COLLATE ascii_bin NULL,
  expires_at DATETIME NOT NULL,
  KEY idx_passkey_expiry (expires_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE feedbacks (
  id INT NOT NULL AUTO_INCREMENT COMMENT 'Unique identifier',
  createdAt TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updatedAt TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  deletedAt TIMESTAMP NULL DEFAULT NULL COMMENT '删除时间',
  userId INT NOT NULL,
  content VARCHAR(1000) NOT NULL,
  PRIMARY KEY (id),
  KEY idx_feedbacks_user_created (userId, createdAt),
  CONSTRAINT fk_feedbacks_user FOREIGN KEY (userId) REFERENCES users(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE `email_verification_codes` (
  `createdAt` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updatedAt` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  `id` int NOT NULL AUTO_INCREMENT COMMENT 'Unique identifier',
  `deletedAt` timestamp NULL DEFAULT NULL COMMENT '删除时间',
  `email` varchar(255) NOT NULL,
  `purpose` varchar(32) NOT NULL,
  `codeHash` char(64) NOT NULL,
  `expiresAt` timestamp NOT NULL,
  `sentAt` timestamp NOT NULL,
  `consumedAt` timestamp NULL DEFAULT NULL,
  `failedAttempts` int NOT NULL DEFAULT '0',
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_email_verification_code_email_purpose` (`email`,`purpose`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE `projects` (
  `createdAt` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `createdBy` int NULL DEFAULT NULL COMMENT '创建人用户ID',
  `updatedAt` timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  `updatedBy` int NULL DEFAULT NULL COMMENT '更新人用户ID',
  `id` int NOT NULL AUTO_INCREMENT COMMENT 'Unique identifier',
  `description` varchar(500) NULL DEFAULT NULL COMMENT '项目描述',
  `deletedAt` timestamp NULL DEFAULT NULL COMMENT '删除时间',
  `effectiveTimeStart` timestamp NULL DEFAULT NULL COMMENT '生效开始时间',
  `effectiveTimeEnd` timestamp NULL DEFAULT NULL COMMENT '生效结束时间',
  `name` varchar(100) NOT NULL DEFAULT '' COMMENT '项目名称',
  `type` char(1) NOT NULL COMMENT '项目类型：1 社招，2 校招',
  `isEnabled` tinyint NOT NULL DEFAULT '1' COMMENT '启用/禁用',
  `isSystemDefault` tinyint NOT NULL DEFAULT '0' COMMENT '系统默认',
  PRIMARY KEY (`id`),
  KEY `idx_project_type` (`type`),
  KEY `idx_project_deleted_at` (`deletedAt`),
  KEY `idx_project_effective_time` (`effectiveTimeStart`,`effectiveTimeEnd`),
  CONSTRAINT `chk_project_type` CHECK (`type` IN ('1', '2'))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- ============================================================
-- 记账 H5 v1 核心表结构
-- Database: MySQL 8.0+
--
-- 约定：
-- 1. 金额统一使用最小货币单位存储，例如人民币：分
-- 2. categories / accounts 均为用户级数据
-- 3. 系统默认数据在用户初始化时复制给用户
-- 4. 分类、账户均采用停用 + 软删除
-- 5. transactions 当前支持：支出 / 收入 / 转账
-- ============================================================

-- ============================================================
-- 1. 分类图标表
-- ============================================================
CREATE TABLE category_icons (
    id              BIGINT UNSIGNED NOT NULL AUTO_INCREMENT COMMENT '图标ID',
    iconKey        VARCHAR(64) NOT NULL COMMENT '图标唯一标识，例如 food、transport、shopping',
    iconName       VARCHAR(64) NOT NULL COMMENT '图标名称，例如 餐饮、交通',
    groupKey       VARCHAR(32) NOT NULL DEFAULT 'other' COMMENT '图标分组标识',
    svgContent     MEDIUMTEXT NOT NULL COMMENT 'SVG完整内容',
    color           VARCHAR(7) NOT NULL DEFAULT '#64748B' COMMENT '图标主题色，格式为#RRGGBB',
    isSystemDefault TINYINT UNSIGNED NOT NULL DEFAULT 1 COMMENT '是否系统内置：0否，1是',
    isEnabled       TINYINT UNSIGNED NOT NULL DEFAULT 1 COMMENT '是否启用：0停用，1启用',
    createdAt      DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间',
    updatedAt      DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3)
                    ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '更新时间',
    PRIMARY KEY (id),
    UNIQUE KEY uk_category_icons_key (iconKey),
    KEY idx_category_icons_is_enabled (isEnabled)
) ENGINE=InnoDB
  DEFAULT CHARSET=utf8mb4
  COLLATE=utf8mb4_0900_ai_ci
  COMMENT='分类图标资源表';

INSERT INTO category_icons (iconKey, iconName, svgContent, color) VALUES
('food', '餐饮', '<svg viewBox="0 0 24 24"><path d="M7 3v8m3-8v8M5 7h7m-3 4v10M17 3v18m0-18c3 2 3 7 0 9" fill="none" stroke="currentColor" stroke-width="2"/></svg>', '#FF7A1A'),
('transport', '交通', '<svg viewBox="0 0 24 24"><path d="M5 16V7c0-3 14-3 14 0v9M5 13h14M8 18h.01M16 18h.01" fill="none" stroke="currentColor" stroke-width="2"/></svg>', '#347DF0'),
('shopping', '购物', '<svg viewBox="0 0 24 24"><path d="M5 8h14l-1 13H6L5 8zm4 0a3 3 0 016 0" fill="none" stroke="currentColor" stroke-width="2"/></svg>', '#8657E8'),
('housing', '住房', '<svg viewBox="0 0 24 24"><path d="M3 11l9-8 9 8v10h-6v-7H9v7H3V11z" fill="none" stroke="currentColor" stroke-width="2"/></svg>', '#25BF70'),
('entertainment', '娱乐', '<svg viewBox="0 0 24 24"><path d="M7 8h10l3 10-3 2-3-4h-4l-3 4-3-2L7 8zm3 4H7m1.5-1.5v3M16 12h.01M18 14h.01" fill="none" stroke="currentColor" stroke-width="2"/></svg>', '#F45272'),
('medical', '医疗', '<svg viewBox="0 0 24 24"><path d="M9 3h6v6h6v6h-6v6H9v-6H3V9h6V3z" fill="none" stroke="currentColor" stroke-width="2"/></svg>', '#F05468'),
('education', '教育', '<svg viewBox="0 0 24 24"><path d="M2 8l10-5 10 5-10 5L2 8zm4 3v6c4 3 8 3 12 0v-6" fill="none" stroke="currentColor" stroke-width="2"/></svg>', '#F2A30B'),
('gift', '人情', '<svg viewBox="0 0 24 24"><path d="M3 10h18v11H3V10zm-1-4h20v4H2V6zm10 0v15M12 6C8 6 7 2 9 2c2 0 3 4 3 4zm0 0c4 0 5-4 3-4-2 0-3 4-3 4z" fill="none" stroke="currentColor" stroke-width="2"/></svg>', '#F34F72'),
('communication', '通讯', '<svg viewBox="0 0 24 24"><path d="M6 2h12v20H6V2zm4 17h4" fill="none" stroke="currentColor" stroke-width="2"/></svg>', '#3B7EF2'),
('subscription', '订阅', '<svg viewBox="0 0 24 24"><path d="M4 5h16v14H4V5zm6 4l5 3-5 3V9z" fill="none" stroke="currentColor" stroke-width="2"/></svg>', '#8D50EA'),
('finance', '金融', '<svg viewBox="0 0 24 24"><path d="M3 9l9-6 9 6M5 10v8m5-8v8m4-8v8m5-8v8M3 21h18" fill="none" stroke="currentColor" stroke-width="2"/></svg>', '#42CDB2'),
('salary', '工资', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 7.5A2.5 2.5 0 0 1 6.5 5H18a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H6.5A2.5 2.5 0 0 1 4 16.5v-9Z"/><path d="M4.5 8H18"/><path d="M14.5 11.5h5.5v4h-5.5a2 2 0 0 1 0-4Z"/><circle cx="16" cy="13.5" r=".75" fill="currentColor" stroke="none"/></svg>', '#347DF0'),
('bonus', '奖金', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M8 3h8l-1.5 5h-5L8 3Z"/><circle cx="12" cy="13" r="5"/><path d="m12 10.2.9 1.8 2 .3-1.45 1.4.35 2-1.8-.95-1.8.95.35-2-1.45-1.4 2-.3.9-1.8Z"/></svg>', '#F2A30B'),
('part-time', '兼职', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="7" width="18" height="12" rx="3"/><path d="M9 7V5.5A1.5 1.5 0 0 1 10.5 4h3A1.5 1.5 0 0 1 15 5.5V7"/><path d="M3 11.5c2.8 1.4 5.8 2.1 9 2.1s6.2-.7 9-2.1"/><path d="M10.5 13.5h3"/></svg>', '#6755E8'),
('investment', '理财', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 18V6"/><path d="M4 18h16"/><path d="m7 14 4-4 3 3 5-6"/><path d="M15.5 7H19v3.5"/></svg>', '#42CDB2'),
('gift-money', '礼金', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="9" width="18" height="11" rx="2"/><path d="M12 9v11"/><path d="M3 13h18"/><path d="M12 9H8.5A2.5 2.5 0 1 1 11 6.5L12 9Z"/><path d="M12 9h3.5A2.5 2.5 0 1 0 13 6.5L12 9Z"/></svg>', '#F34F72'),
('other', '其他', '<svg viewBox="0 0 24 24"><circle cx="5" cy="12" r="1.5"/><circle cx="12" cy="12" r="1.5"/><circle cx="19" cy="12" r="1.5"/></svg>', '#64748B');

UPDATE category_icons SET groupKey = 'food' WHERE iconKey IN ('food');
UPDATE category_icons SET groupKey = 'transport' WHERE iconKey IN ('transport');
UPDATE category_icons SET groupKey = 'shopping' WHERE iconKey IN ('shopping');
UPDATE category_icons SET groupKey = 'housing' WHERE iconKey IN ('housing');
UPDATE category_icons SET groupKey = 'entertainment' WHERE iconKey IN ('entertainment', 'subscription');
UPDATE category_icons SET groupKey = 'medical' WHERE iconKey IN ('medical');
UPDATE category_icons SET groupKey = 'education' WHERE iconKey IN ('education');
UPDATE category_icons SET groupKey = 'social' WHERE iconKey IN ('gift', 'gift-money', 'communication');
UPDATE category_icons SET groupKey = 'income' WHERE iconKey IN ('salary', 'bonus', 'part-time', 'investment');
UPDATE category_icons SET groupKey = 'finance' WHERE iconKey IN ('finance');

INSERT INTO category_icons (iconKey, iconName, groupKey, svgContent, color) VALUES
('breakfast', '早餐', 'food', '<svg viewBox="0 0 24 24"><path d="M4 10h16a8 8 0 0 1-16 0Zm3 9h10M6 7h12" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"/></svg>', '#FF6B35'),
('dessert', '甜点', 'food', '<svg viewBox="0 0 24 24"><path d="M5 10h14l-2 10H7L5 10Zm2-1c1-4 9-4 10 0M9 5c0-2 2-3 3-1" fill="none" stroke="currentColor" stroke-width="2"/></svg>', '#F45272'),
('fruit', '水果', 'food', '<svg viewBox="0 0 24 24"><path d="M12 7c-7-4-10 8-4 13 2 2 3 0 4 0s2 2 4 0c6-5 3-17-4-13Zm0 0c0-3 2-5 5-5" fill="none" stroke="currentColor" stroke-width="2"/></svg>', '#35B85A'),
('snack', '零食', 'food', '<svg viewBox="0 0 24 24"><path d="M8 4h8l3 5-7 11L5 9l3-5Zm0 0 4 5 4-5" fill="none" stroke="currentColor" stroke-width="2"/></svg>', '#FF864A'),
('pizza', '外卖', 'food', '<svg viewBox="0 0 24 24"><path d="M4 20 12 3l8 17H4Zm4-5h.01M14 11h.01M15 17h.01" fill="none" stroke="currentColor" stroke-width="2"/></svg>', '#FF6334'),
('bus', '公交', 'transport', '<svg viewBox="0 0 24 24"><rect x="5" y="3" width="14" height="17" rx="3" fill="none" stroke="currentColor" stroke-width="2"/><path d="M5 13h14M8 7h8M8 21v-1m8 1v-1" fill="none" stroke="currentColor" stroke-width="2"/></svg>', '#347DF0'),
('train', '地铁', 'transport', '<svg viewBox="0 0 24 24"><rect x="6" y="2" width="12" height="17" rx="5" fill="none" stroke="currentColor" stroke-width="2"/><path d="M6 12h12M9 22l3-3 3 3" fill="none" stroke="currentColor" stroke-width="2"/></svg>', '#8657E8'),
('taxi', '打车', 'transport', '<svg viewBox="0 0 24 24"><path d="m5 11 2-5h10l2 5v8H5v-8Zm3-5 1-2h6l1 2M5 14h14" fill="none" stroke="currentColor" stroke-width="2"/></svg>', '#25BF70'),
('flight', '机票', 'transport', '<svg viewBox="0 0 24 24"><path d="m2 16 20-8-1-3-8 2-5-4-2 1 3 5-5 2-2-2-1 1 1 6Z" fill="none" stroke="currentColor" stroke-width="2"/></svg>', '#347DF0'),
('fuel', '加油', 'transport', '<svg viewBox="0 0 24 24"><path d="M5 21V3h10v18M4 21h12M8 7h4m6 3 2 2v6a2 2 0 0 1-4 0v-5" fill="none" stroke="currentColor" stroke-width="2"/></svg>', '#F44336'),
('private-car', '私家车', 'transport', '<svg viewBox="0 0 24 24"><path d="m4 12 2-5h12l2 5v7H4v-7Zm0 2h16M7 19v2m10-2v2M7 16h.01M17 16h.01" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"/></svg>', '#347DF0'),
('charging', '充电', 'transport', '<svg viewBox="0 0 24 24"><path d="M5 21V3h10v18M4 21h12M8 7h4m6 3 2 2v6a2 2 0 0 1-4 0v-5M11 9l-2 4h3l-2 4" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg>', '#35B85A'),
('parking', '停车', 'transport', '<svg viewBox="0 0 24 24"><rect x="3" y="3" width="18" height="18" rx="3" fill="none" stroke="currentColor" stroke-width="2"/><path d="M9 17V7h4a3 3 0 0 1 0 6H9" fill="none" stroke="currentColor" stroke-width="2"/></svg>', '#347DF0'),
('toll', '过路费', 'transport', '<svg viewBox="0 0 24 24"><path d="M3 7h18M6 7v14m12-14v14M8 12h8m-4-5V3M9 21l3-5 3 5" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg>', '#F2A30B'),
('car-rental', '租车', 'transport', '<svg viewBox="0 0 24 24"><path d="m3 13 2-5h14l2 5v6H3v-6Zm0 2h18M6 19v2m12-2v2M7 17h.01M17 17h.01M9 5h6" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"/></svg>', '#8657E8'),
('cruise', '游轮', 'transport', '<svg viewBox="0 0 24 24"><path d="M3 14h18l-3 6H6l-3-6Zm4 0V8h10v6M10 8V4h4v4M2 22c2-1 4-1 6 0s4 1 6 0 4-1 6 0" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg>', '#347DF0'),
('cart', '日用', 'shopping', '<svg viewBox="0 0 24 24"><path d="M3 4h2l2 12h11l2-8H6m3 12h.01M17 20h.01" fill="none" stroke="currentColor" stroke-width="2"/></svg>', '#F45272'),
('clothes', '服饰', 'shopping', '<svg viewBox="0 0 24 24"><path d="m8 4-5 4 3 4 2-2v11h8V10l2 2 3-4-5-4c-1 3-7 3-8 0Z" fill="none" stroke="currentColor" stroke-width="2"/></svg>', '#8657E8'),
('phone', '数码', 'shopping', '<svg viewBox="0 0 24 24"><rect x="6" y="2" width="12" height="20" rx="2" fill="none" stroke="currentColor" stroke-width="2"/><path d="M10 18h4" fill="none" stroke="currentColor" stroke-width="2"/></svg>', '#347DF0'),
('furniture', '家具', 'housing', '<svg viewBox="0 0 24 24"><path d="M5 12V8a3 3 0 0 1 3-3h8a3 3 0 0 1 3 3v4M3 11v7h18v-7M6 18v3m12-3v3" fill="none" stroke="currentColor" stroke-width="2"/></svg>', '#9A674F'),
('movie', '电影', 'entertainment', '<svg viewBox="0 0 24 24"><rect x="3" y="6" width="18" height="14" rx="2" fill="none" stroke="currentColor" stroke-width="2"/><path d="m8 3 3 3m2-3 3 3m-2 5v5l4-2.5-4-2.5Z" fill="none" stroke="currentColor" stroke-width="2"/></svg>', '#8657E8'),
('music', '音乐', 'entertainment', '<svg viewBox="0 0 24 24"><path d="M9 18V5l10-2v13M9 18a3 3 0 1 1-3-3h3m10 1a3 3 0 1 1-3-3h3" fill="none" stroke="currentColor" stroke-width="2"/></svg>', '#F45272'),
('travel', '旅行', 'entertainment', '<svg viewBox="0 0 24 24"><path d="M3 18c5-2 8-6 10-15 5 4 7 9 8 15H3Zm6-1c1-3 4-5 8-6" fill="none" stroke="currentColor" stroke-width="2"/></svg>', '#35B85A'),
('pet', '宠物', 'entertainment', '<svg viewBox="0 0 24 24"><circle cx="7" cy="7" r="2"/><circle cx="17" cy="7" r="2"/><circle cx="4" cy="13" r="2"/><circle cx="20" cy="13" r="2"/><path d="M7 18c0-5 10-5 10 0 0 4-3 3-5 2-2 1-5 2-5-2Z" fill="currentColor"/></svg>', '#9A674F'),
('fitness', '健身', 'medical', '<svg viewBox="0 0 24 24"><path d="M3 9v6m3-8v10m12-10v10m3-8v6M6 12h12" fill="none" stroke="currentColor" stroke-width="2"/></svg>', '#347DF0'),
('medicine', '药品', 'medical', '<svg viewBox="0 0 24 24"><path d="M7 4a4 4 0 0 1 6 0l7 7a4 4 0 0 1-6 6L7 10a4 4 0 0 1 0-6Zm2 9 6-6" fill="none" stroke="currentColor" stroke-width="2"/></svg>', '#F44336'),
('books', '书籍', 'education', '<svg viewBox="0 0 24 24"><path d="M4 4h7v16H4a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2Zm16 0h-7v16h7a2 2 0 0 1 2 2V6a2 2 0 0 0-2-2Z" fill="none" stroke="currentColor" stroke-width="2"/></svg>', '#F2A30B'),
('handshake', '礼尚往来', 'social', '<svg viewBox="0 0 24 24"><path d="m3 8 5-3 4 2 4-2 5 3-3 8-5 4-3-2-2 1-5-5V8Zm5-3 4 7 3-2" fill="none" stroke="currentColor" stroke-width="2"/></svg>', '#347DF0');

INSERT INTO category_icons (iconKey, iconName, groupKey, svgContent, color) VALUES
('present', '礼物', 'social', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M5 10h14v11H5V10Zm-2-4h18v4H3V6Zm9 0v15M12 6c-8 0-7-6-3-4l3 4Zm0 0c8 0 7-6 3-4l-3 4Z"/></svg>', '#F45272'),
('lunch', '午餐', 'food', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 12a8 8 0 0 0 16 0H4Zm3 8h10M8 8V5m4 3V3m4 5V5"/></svg>', '#FF7A1A'),
('dinner', '晚餐', 'food', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 14h18M5 14a7 7 0 0 1 14 0M12 7V5m-2 0h4M4 18h16M7 21h10"/></svg>', '#FF7A1A'),
('drinks', '酒水饮料', 'food', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M7 4h10l-1 17H8L7 4Zm0 5h10m-5 0 3-7h3"/></svg>', '#FF7A1A'),
('railway', '火车', 'transport', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M5 4h14v13H5V4Zm0 8h14M9 4v8m6-8v8M8 17l-3 5m11-5 3 5M7 20h10M8 15h.01M16 15h.01"/></svg>', '#347DF0'),
('beauty', '美妆', 'shopping', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M9 11h6v10H9V11Zm1 0V5l4-2v8M8 21h8"/></svg>', '#F45272'),
('appliances', '家电', 'shopping', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M5 3h14v18H5V3Zm0 5h14M8 6h.01M16 6h.01"/></svg>', '#F45272'),
('shopping-other', '其他购物', 'shopping', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M5 8h14l1 13H4L5 8Zm3 0V6a4 4 0 0 1 8 0v2M9 14h.01M12 14h.01M15 14h.01"/></svg>', '#F45272'),
('rent', '房租', 'housing', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m3 10 9-7 9 7M5 9v12h14V9M9 21v-7h6v7"/></svg>', '#9A674F'),
('mortgage', '房贷', 'housing', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m3 9 9-6 9 6M5 8v13h14V8m-7 4v7m2-6h-3a1 1 0 0 0 0 3h2a1 1 0 0 1 0 3h-3"/></svg>', '#9A674F'),
('utilities', '水电', 'housing', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M8 3c-2 3-5 6-5 9a5 5 0 0 0 10 0c0-3-3-6-5-9Zm10 0-4 8h4l-2 10 6-12h-4l2-6"/></svg>', '#9A674F'),
('gas', '燃气', 'housing', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 2c1 5 7 7 7 12a7 7 0 0 1-14 0c0-3 2-5 4-7 0 3 1 4 2 4 2-2 2-5 1-9Zm0 12c-2 2-3 3-3 4a3 3 0 0 0 6 0c0-1-1-2-3-4Z"/></svg>', '#9A674F'),
('property', '物业', 'housing', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 21V4h10v17M14 9h6v12M2 21h20M7 8h4m-4 4h4m-4 4h4m6-3h.01M17 17h.01"/></svg>', '#9A674F'),
('game', '游戏', 'entertainment', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M7 7h10a4 4 0 0 1 4 4l1 7a2 2 0 0 1-3 2l-4-3H9l-4 3a2 2 0 0 1-3-2l1-7a4 4 0 0 1 4-4Zm-2 5h6m-3-3v6m8-3h.01M18 14h.01"/></svg>', '#8657E8'),
('party', '聚会', 'entertainment', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m4 21 4-12 7 7-11 5ZM8 9l7 7M13 3v3m5-1-2 3m5 2h-3M7 4l2 2m10 11 2 2"/></svg>', '#8657E8'),
('outpatient', '门诊', 'medical', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 6h16v15H4V6Zm4 0V3h8v3m-4 5v6m-3-3h6"/></svg>', '#F44336'),
('hospital', '住院', 'medical', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M5 21V3h14v18M2 21h20M10 21v-5h4v5m-2-14v6m-3-3h6"/></svg>', '#F44336'),
('healthcare', '保健', 'medical', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 21S3 15 3 8a5 5 0 0 1 9-3 5 5 0 0 1 9 3c0 7-9 13-9 13ZM4 12h4l2-4 3 8 2-4h5"/></svg>', '#F44336'),
('tuition', '学费', 'education', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m2 8 10-5 10 5-10 5-10-5Zm4 2v7c4 3 8 3 12 0v-7m4-2v9"/></svg>', '#F2A30B'),
('training', '培训', 'education', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 3h18v12H3V3Zm9 12v6m-4 0 4-3 4 3M7 8h10m-10 3h6"/></svg>', '#F2A30B'),
('exams', '考试', 'education', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M8 4H5v17h14V4h-3M8 2h8v4H8V2Zm0 9 2 2 4-4m-6 8h8"/></svg>', '#F2A30B'),
('red-packet', '红包', 'social', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M5 3h14v18H5V3Zm0 4 7 5 7-5m-7 5v6m-3-3h6"/></svg>', '#F45272'),
('treat', '请客', 'social', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 3v6a3 3 0 0 0 6 0V3M7 3v18m11 0V3c-4 3-4 9 0 10"/></svg>', '#F45272'),
('internet', '网费', 'social', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 7a15 15 0 0 1 18 0M6 11a10 10 0 0 1 12 0m-9 4a5 5 0 0 1 6 0m-3 4h.01"/></svg>', '#347DF0'),
('delivery', '快递', 'social', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m3 7 9-4 9 4v10l-9 4-9-4V7Zm0 0 9 4 9-4M12 11v10M7 5l9 4"/></svg>', '#347DF0'),
('media', '影音', 'entertainment', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 4h18v14H3V4Zm7 4 5 3-5 3V8Zm-3 14h10m-5-4v4"/></svg>', '#8657E8'),
('membership', '会员', 'entertainment', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 6h18v14H3V6Zm4 4 3 2 2-3 2 3 3-2-1 6H8l-1-6Z"/></svg>', '#8657E8'),
('software', '软件', 'entertainment', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 4h18v16H3V4Zm0 4h18m-12 4-3 2 3 2m6-4 3 2-3 2"/></svg>', '#8657E8'),
('cloud', '云服务', 'entertainment', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M7 18a5 5 0 0 1-1-10 6 6 0 0 1 12-1 5 5 0 0 1 0 11H7Zm5-7v10m-3-7 3-3 3 3"/></svg>', '#8657E8'),
('fee', '手续费', 'finance', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M5 3h14v18l-3-2-4 2-4-2-3 2V3Zm3 5h8m-8 4h8m-8 4h4"/></svg>', '#35B85A'),
('interest', '利息', 'finance', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 17 5 3 6-8 5 5M16 12h4v4M4 4v16h16"/></svg>', '#35B85A'),
('insurance', '保险', 'finance', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m12 3 8 3v6c0 5-8 9-8 9s-8-4-8-9V6l8-3Zm-4 9 3 3 5-6"/></svg>', '#35B85A'),
('tax', '税费', 'finance', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 21h16M6 21V10m4 11V10m4 11V10m4 11V10M3 8l9-5 9 5H3Z"/></svg>', '#35B85A'),
('charity', '公益', 'other', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 12s-5-3-5-6a3 3 0 0 1 5-2 3 3 0 0 1 5 2c0 3-5 6-5 6ZM2 16h4l4-2h5a2 2 0 0 1 0 4h-5m5 0 5-3 2 2-7 5H8l-6-3"/></svg>', '#64748B'),
('repair', '维修', 'other', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M14 3a6 6 0 0 0-7 7L3 18a2 2 0 0 0 3 3l8-8a6 6 0 0 0 7-7l-4 4-3-3 4-4h-4Z"/></svg>', '#64748B'),
('loss', '丢失', 'other', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 7h16v14H4V7Zm3 0V3h10v4m-8 5 6 5m0-5-6 5"/></svg>', '#64748B'),
('miscellaneous', '其他支出', 'other', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 4h6v6H4V4Zm10 0h6v6h-6V4ZM4 14h6v6H4v-6Zm13 0v6m-3-3h6"/></svg>', '#64748B')
ON DUPLICATE KEY UPDATE iconName = VALUES(iconName), groupKey = VALUES(groupKey), svgContent = VALUES(svgContent), color = VALUES(color);

-- 景点门票、纪念品和住宿分类图标，沿用 24px 圆角线框风格。
INSERT INTO category_icons (iconKey, iconName, groupKey, svgContent, color) VALUES
('attraction-ticket', '景点门票', 'entertainment', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 5h16v4a3 3 0 0 0 0 6v4H4v-4a3 3 0 0 0 0-6V5Z"/><path d="M15 5v2m0 4v2m0 4v2M7 10l2-2 3 4H7"/></svg>', '#8657E8'),
('souvenir', '纪念品', 'shopping', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="8" cy="6" r="3"/><path d="m10 8 3 3m-1 1 4-4 6 6-7 7-6-6 3-3Z"/><path d="m16 12 .8 1.6 1.7.3-1.2 1.2.3 1.7-1.6-.8-1.6.8.3-1.7-1.2-1.2 1.7-.3.8-1.6Z"/></svg>', '#F45272'),
('accommodation', '住宿', 'housing', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 7v14m18-7v7M3 17h18v-5a2 2 0 0 0-2-2h-8v7"/><path d="M3 17V9h5a3 3 0 0 1 3 3"/><path d="M3 20h18"/><circle cx="7" cy="13" r="1"/></svg>', '#25BF70'),
('hotel', '酒店', 'housing', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="5" y="3" width="14" height="18" rx="1"/><path d="M3 21h18M10 21v-5h4v5M9 7h1m4 0h1m-6 4h1m4 0h1"/></svg>', '#25BF70'),
('homestay', '民宿', 'housing', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m3 10 9-7 9 7M5 9v12h14V9M9 21v-6h6v6M16 6V3h3v5"/><rect x="10" y="9" width="4" height="3" rx=".5"/></svg>', '#25BF70'),
('accommodation-other', '其它住宿', 'housing', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M5 3h14v18H5V3ZM8 6h8v6H8V6Z"/><circle cx="9" cy="9" r=".5" fill="currentColor" stroke="none"/><circle cx="12" cy="9" r=".5" fill="currentColor" stroke="none"/><circle cx="15" cy="9" r=".5" fill="currentColor" stroke="none"/><path d="M15 16h1"/></svg>', '#25BF70')
ON DUPLICATE KEY UPDATE iconName = VALUES(iconName), groupKey = VALUES(groupKey), svgContent = VALUES(svgContent), color = VALUES(color);

-- ============================================================
-- 2. 分类表
-- ============================================================
CREATE TABLE ledgers (
    id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    userId INT NOT NULL,
    name VARCHAR(32) NOT NULL,
    systemKey VARCHAR(16) NULL,
    templateId VARCHAR(16) NOT NULL DEFAULT 'standard',
    isArchived BOOLEAN NOT NULL DEFAULT FALSE,
    createdAt DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    updatedAt DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
    PRIMARY KEY (id),
    UNIQUE KEY uq_ledgers_user_id (userId, id),
    UNIQUE KEY uq_ledgers_user_name (userId, name),
    UNIQUE KEY uq_ledgers_user_system_key (userId, systemKey),
    CONSTRAINT fk_ledgers_user FOREIGN KEY (userId) REFERENCES users(id),
    CONSTRAINT chk_ledgers_default_active CHECK (systemKey IS NULL OR systemKey <> 'default' OR isArchived = FALSE)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE categories (
    ledgerId BIGINT UNSIGNED NOT NULL,
    UNIQUE KEY uq_categories_ledger_id (userId, ledgerId, id),
    CONSTRAINT fk_categories_ledger FOREIGN KEY (userId, ledgerId) REFERENCES ledgers(userId, id),
    id                  BIGINT UNSIGNED NOT NULL AUTO_INCREMENT COMMENT '分类ID',
    userId             INT NOT NULL COMMENT '所属用户ID',
    categoryType       TINYINT UNSIGNED NOT NULL COMMENT '分类类型：1支出，2收入',
    parentId           BIGINT UNSIGNED DEFAULT NULL COMMENT '父分类ID；NULL表示一级分类',
    name                VARCHAR(12) NOT NULL COMMENT '分类名称',
    remark              VARCHAR(50) DEFAULT NULL COMMENT '分类备注',
    iconId             BIGINT UNSIGNED DEFAULT NULL COMMENT '图标ID，关联category_icons.id',
    systemKey          VARCHAR(64) DEFAULT NULL COMMENT '系统默认分类标识，例如 expense_food；自定义分类为空',
    isSystemDefault   TINYINT UNSIGNED NOT NULL DEFAULT 0 COMMENT '是否由系统默认分类初始化：0否，1是',
    sortOrder          INT UNSIGNED NOT NULL DEFAULT 0 COMMENT '排序值，越小越靠前',
    isEnabled           TINYINT UNSIGNED NOT NULL DEFAULT 1 COMMENT '是否启用：0停用，1启用',
    deletedAt          DATETIME(3) DEFAULT NULL COMMENT '软删除时间；NULL表示未删除',
    createdAt          DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT '创建时间',
    updatedAt          DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3)
                        ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '更新时间',
    PRIMARY KEY (id),
    UNIQUE KEY uk_categories_ledger_system (ledgerId, systemKey),
    KEY idx_categories_user_type_is_enabled
        (userId, categoryType, isEnabled, deletedAt),
    KEY idx_categories_parent
        (parentId),
    KEY idx_categories_user_parent_sort
        (userId, parentId, sortOrder),
    KEY idx_categories_icon
        (iconId),
    CONSTRAINT fk_categories_parent_ledger
        FOREIGN KEY (userId, ledgerId, parentId)
        REFERENCES categories(userId, ledgerId, id),
    CONSTRAINT fk_categories_icon
        FOREIGN KEY (iconId)
        REFERENCES category_icons(id),
    CONSTRAINT fk_categories_user
        FOREIGN KEY (userId)
        REFERENCES users(id),
    CONSTRAINT chk_categories_type
        CHECK (categoryType IN (1, 2)),
    CONSTRAINT chk_categories_is_enabled
        CHECK (isEnabled IN (0, 1)),
    CONSTRAINT chk_categories_system_default
        CHECK (isSystemDefault IN (0, 1))
) ENGINE=InnoDB
  DEFAULT CHARSET=utf8mb4
  COLLATE=utf8mb4_0900_ai_ci
  COMMENT='用户收支分类表';

-- ============================================================
-- 3. 账户表
-- ============================================================
CREATE TABLE accounts (
    id                  BIGINT UNSIGNED NOT NULL AUTO_INCREMENT COMMENT '账户ID',
    userId             INT NOT NULL COMMENT '所属用户ID',
    name                VARCHAR(50) NOT NULL COMMENT '账户名称，例如现金、微信、支付宝',
    accountType        TINYINT UNSIGNED NOT NULL COMMENT
                        '一级类型：1现金，10信用账户，20储蓄账户，30虚拟账户，99其他',
    accountSubType     SMALLINT UNSIGNED DEFAULT NULL COMMENT
                        '二级类型：201信用卡，202消费信贷，301借记卡，302存折，401在线支付，402现金券，403储值卡',
    accountNature      TINYINT UNSIGNED NOT NULL COMMENT
                        '账户性质：1资产，2负债',
    institutionName    VARCHAR(100) DEFAULT NULL COMMENT '银行或服务商名称',
    accountNumberLast4 CHAR(4) DEFAULT NULL COMMENT '账号后四位；不保存完整卡号',
    creditLimit        BIGINT UNSIGNED DEFAULT NULL COMMENT '信用额度，最小货币单位',
    iconKey             VARCHAR(64) DEFAULT NULL COMMENT
                        '账户图标标识，例如cash、bank-card、wechat',
    systemKey          VARCHAR(64) DEFAULT NULL COMMENT
                        '系统默认账户标识，例如 cash、wechat、alipay；自定义账户为空',
    isSystemDefault   TINYINT UNSIGNED NOT NULL DEFAULT 0 COMMENT
                        '是否由系统默认账户初始化：0否，1是',
    currency            CHAR(3) NOT NULL DEFAULT 'CNY' COMMENT
                        'ISO 4217币种代码，例如CNY、USD',
    initialBalance     BIGINT NOT NULL DEFAULT 0 COMMENT
                        '初始余额，最小货币单位，例如人民币分',
    currentBalance     BIGINT NOT NULL DEFAULT 0 COMMENT
                        '当前余额，最小货币单位，例如人民币分',
    includeInNetWorth  TINYINT UNSIGNED NOT NULL DEFAULT 1 COMMENT
                        '是否计入净资产：0否，1是',
    sortOrder          INT UNSIGNED NOT NULL DEFAULT 0 COMMENT
                        '排序值，越小越靠前',
    isEnabled           TINYINT UNSIGNED NOT NULL DEFAULT 1 COMMENT
                        '是否启用：0停用，1启用',
    remark              VARCHAR(255) DEFAULT NULL COMMENT '账户备注',
    deletedAt          DATETIME(3) DEFAULT NULL COMMENT
                        '软删除时间；NULL表示未删除',
    createdAt          DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT
                        '创建时间',
    updatedAt          DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3)
                        ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '更新时间',
    PRIMARY KEY (id),
    UNIQUE KEY uk_accounts_user_system_key
        (userId, systemKey),
    KEY idx_accounts_user_is_enabled
        (userId, isEnabled, deletedAt),
    KEY idx_accounts_user_sort
        (userId, sortOrder),
    KEY idx_accounts_user_type
        (userId, accountType, accountSubType),
    CONSTRAINT chk_accounts_type
        CHECK (accountType IN (1, 10, 20, 30, 99)),
    CONSTRAINT chk_accounts_nature
        CHECK (accountNature IN (1, 2)),
    CONSTRAINT chk_accounts_credit_limit
        CHECK (creditLimit IS NULL OR creditLimit >= 0),
    CONSTRAINT fk_accounts_user
        FOREIGN KEY (userId)
        REFERENCES users(id),
    CONSTRAINT chk_accounts_is_enabled
        CHECK (isEnabled IN (0, 1)),
    CONSTRAINT chk_accounts_include_net_worth
        CHECK (includeInNetWorth IN (0, 1)),
    CONSTRAINT chk_accounts_system_default
        CHECK (isSystemDefault IN (0, 1))
) ENGINE=InnoDB
  DEFAULT CHARSET=utf8mb4
  COLLATE=utf8mb4_0900_ai_ci
  COMMENT='用户资金账户表';

-- ============================================================
-- 4. 流水表
-- ============================================================
CREATE TABLE members (
    ledgerId BIGINT UNSIGNED NOT NULL,
    UNIQUE KEY uq_members_ledger_id (userId, ledgerId, id),
    CONSTRAINT fk_members_ledger FOREIGN KEY (userId, ledgerId) REFERENCES ledgers(userId, id),
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  userId INT NOT NULL,
  name VARCHAR(12) NOT NULL,
  iconKey VARCHAR(64) NOT NULL,
  systemKey VARCHAR(64) NULL,
  isSystemDefault TINYINT(1) NOT NULL DEFAULT 0,
  sortOrder INT UNSIGNED NOT NULL DEFAULT 0,
  deletedAt DATETIME(3) NULL,
  createdAt DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updatedAt DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  PRIMARY KEY (id),
  UNIQUE KEY uk_members_ledger_system (ledgerId, systemKey),
  CONSTRAINT fk_members_user FOREIGN KEY (userId) REFERENCES users(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE expense_projects (
    ledgerId BIGINT UNSIGNED NOT NULL,
    UNIQUE KEY uq_expense_projects_ledger_id (userId, ledgerId, id),
    CONSTRAINT fk_expense_projects_ledger FOREIGN KEY (userId, ledgerId) REFERENCES ledgers(userId, id),
 id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
 userId INT NOT NULL,
 name VARCHAR(30) NOT NULL,
 iconKey VARCHAR(64) NOT NULL DEFAULT 'folder',
 startDate DATE NULL,
 endDate DATE NULL,
 remark VARCHAR(500) NULL,
 isArchived TINYINT(1) NOT NULL DEFAULT 0,
 deletedAt DATETIME(3) NULL,
 createdAt DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
 updatedAt DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
 KEY idx_expense_projects_user_status (userId, isArchived, deletedAt),
 CONSTRAINT fk_expense_projects_user FOREIGN KEY (userId) REFERENCES users(id),
 CONSTRAINT chk_expense_projects_dates CHECK (startDate IS NULL OR endDate IS NULL OR endDate >= startDate)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE merchants (
    ledgerId BIGINT UNSIGNED NOT NULL,
    UNIQUE KEY uq_merchants_ledger_id (userId, ledgerId, id),
    CONSTRAINT fk_merchants_ledger FOREIGN KEY (userId, ledgerId) REFERENCES ledgers(userId, id),
 id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
 userId INT NOT NULL,
 name VARCHAR(30) NOT NULL,
 iconKey VARCHAR(64) NOT NULL DEFAULT 'store',
 systemKey VARCHAR(64) NULL,
 isSystemDefault TINYINT(1) NOT NULL DEFAULT 0,
 sortOrder INT NOT NULL DEFAULT 100,
 createdAt DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
 updatedAt DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
 UNIQUE KEY uk_merchants_ledger_system (ledgerId, systemKey),
 KEY idx_merchants_user_sort (userId, sortOrder, id),
 CONSTRAINT fk_merchants_user FOREIGN KEY (userId) REFERENCES users(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE transactions (
    clientRequestId CHAR(36) NULL,
    UNIQUE KEY uk_transactions_request (userId, ledgerId, clientRequestId),
    ledgerId BIGINT UNSIGNED NOT NULL,
    KEY idx_transactions_user_ledger_time (userId, ledgerId, deletedAt, transactionTime DESC, id DESC),
    CONSTRAINT fk_transactions_ledger FOREIGN KEY (userId, ledgerId) REFERENCES ledgers(userId, id),
 merchantId BIGINT UNSIGNED NULL,
 KEY idx_transactions_user_merchant_deleted_time (userId, merchantId, deletedAt, transactionTime, id),
 CONSTRAINT fk_transactions_merchant_ledger FOREIGN KEY (userId, ledgerId, merchantId) REFERENCES merchants(userId, ledgerId, id),
 CONSTRAINT chk_transactions_merchant CHECK (merchantId IS NULL OR transactionType = 1),

 expenseProjectId BIGINT UNSIGNED NULL,
 KEY idx_transactions_user_project_deleted_time (userId, expenseProjectId, deletedAt, transactionTime, id),
 CONSTRAINT fk_transactions_expense_project_ledger FOREIGN KEY (userId, ledgerId, expenseProjectId) REFERENCES expense_projects(userId, ledgerId, id),
 CONSTRAINT chk_transactions_expense_project CHECK (expenseProjectId IS NULL OR transactionType = 1),
    id                  BIGINT UNSIGNED NOT NULL AUTO_INCREMENT COMMENT '流水ID',
    userId             INT NOT NULL COMMENT '所属用户ID',
    transactionType    TINYINT UNSIGNED NOT NULL COMMENT
                        '流水类型：1支出，2收入，3转账',
    amount              BIGINT UNSIGNED NOT NULL COMMENT
                        '交易金额，始终为正整数，使用最小货币单位，例如人民币分',
    categoryId         BIGINT UNSIGNED DEFAULT NULL COMMENT
                        '收支分类ID；支出/收入必填，转账为空',
    memberId BIGINT UNSIGNED NULL,
    accountId          BIGINT UNSIGNED NOT NULL COMMENT
                        '主账户ID；支出=付款账户，收入=收款账户，转账=转出账户',
    targetAccountId   BIGINT UNSIGNED DEFAULT NULL COMMENT
                        '目标账户ID；仅转账使用，表示转入账户',
    currency            CHAR(3) NOT NULL DEFAULT 'CNY' COMMENT
                        '交易币种，ISO 4217代码',
    remark              VARCHAR(500) DEFAULT NULL COMMENT '备注',
    transactionTime    DATETIME(3) NOT NULL COMMENT
                        '记账时间/业务发生时间',
    timePrecision      TINYINT UNSIGNED NOT NULL DEFAULT 2 COMMENT
                        '时间精度：1仅日期，2日期和时刻',
    deletedAt          DATETIME(3) DEFAULT NULL COMMENT
                        '软删除时间；NULL表示正常流水',
    createdAt          DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) COMMENT
                        '创建时间',
    updatedAt          DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3)
                        ON UPDATE CURRENT_TIMESTAMP(3) COMMENT '更新时间',
    PRIMARY KEY (id),
    CONSTRAINT chk_transactions_time_precision
        CHECK (timePrecision IN (1, 2)),
    KEY idx_transactions_user_member_time (userId, memberId, transactionTime DESC),
    CONSTRAINT fk_transactions_member_ledger FOREIGN KEY (userId, ledgerId, memberId) REFERENCES members(userId, ledgerId, id),
    KEY idx_transactions_user_time
        (userId, transactionTime DESC, id DESC),
    KEY idx_transactions_user_type_time
        (userId, transactionType, transactionTime DESC),
    KEY idx_transactions_user_category_time
        (userId, categoryId, transactionTime DESC),
    KEY idx_transactions_user_account_time
        (userId, accountId, transactionTime DESC),
    KEY idx_transactions_target_account_time
        (targetAccountId, transactionTime DESC),
    KEY idx_transactions_user_deleted_time
        (userId, deletedAt, transactionTime DESC),
    CONSTRAINT fk_transactions_category_ledger
        FOREIGN KEY (userId, ledgerId, categoryId) REFERENCES categories(userId, ledgerId, id),
    CONSTRAINT fk_transactions_account
        FOREIGN KEY (accountId)
        REFERENCES accounts(id),
    CONSTRAINT fk_transactions_target_account
        FOREIGN KEY (targetAccountId)
        REFERENCES accounts(id),
    CONSTRAINT fk_transactions_user
        FOREIGN KEY (userId)
        REFERENCES users(id),
    CONSTRAINT chk_transactions_type
        CHECK (transactionType IN (1, 2, 3)),
    CONSTRAINT chk_transactions_amount
        CHECK (amount > 0),
    CONSTRAINT chk_transactions_account_relation
        CHECK (
            targetAccountId IS NULL
            OR targetAccountId <> accountId
        ),
    CONSTRAINT chk_transactions_fields
        CHECK (
            (
                transactionType IN (1, 2)
                AND categoryId IS NOT NULL
                AND targetAccountId IS NULL
            )
            OR
            (
                transactionType = 3
                AND categoryId IS NULL
                AND targetAccountId IS NOT NULL
            )
        )
) ENGINE=InnoDB
  DEFAULT CHARSET=utf8mb4
  COLLATE=utf8mb4_0900_ai_ci
  COMMENT='用户记账流水表';

UPDATE categories AS child
JOIN categories AS parent ON parent.id = child.parentId AND parent.userId = child.userId
JOIN (
  SELECT 'expense_food_breakfast' AS systemKey, 'breakfast' AS iconKey
  UNION ALL SELECT 'expense_food_lunch', 'lunch'
  UNION ALL SELECT 'expense_food_dinner', 'dinner'
  UNION ALL SELECT 'expense_food_fruit', 'fruit'
  UNION ALL SELECT 'expense_food_snacks', 'snack'
  UNION ALL SELECT 'expense_food_drinks', 'drinks'
  UNION ALL SELECT 'expense_transport_bus', 'bus'
  UNION ALL SELECT 'expense_transport_subway', 'train'
  UNION ALL SELECT 'expense_transport_taxi', 'taxi'
  UNION ALL SELECT 'expense_transport_train', 'railway'
  UNION ALL SELECT 'expense_transport_flight', 'flight'
  UNION ALL SELECT 'expense_transport_private_car', 'private-car'
  UNION ALL SELECT 'expense_transport_fuel', 'fuel'
  UNION ALL SELECT 'expense_transport_charging', 'charging'
  UNION ALL SELECT 'expense_transport_parking', 'parking'
  UNION ALL SELECT 'expense_transport_toll', 'toll'
  UNION ALL SELECT 'expense_transport_car_rental', 'car-rental'
  UNION ALL SELECT 'expense_transport_cruise', 'cruise'
  UNION ALL SELECT 'expense_shopping_daily', 'cart'
  UNION ALL SELECT 'expense_shopping_clothing', 'clothes'
  UNION ALL SELECT 'expense_shopping_digital', 'phone'
  UNION ALL SELECT 'expense_shopping_beauty', 'beauty'
  UNION ALL SELECT 'expense_shopping_appliances', 'appliances'
  UNION ALL SELECT 'expense_shopping_other', 'shopping-other'
  UNION ALL SELECT 'expense_shopping_souvenir', 'souvenir'
  UNION ALL SELECT 'expense_housing_rent', 'rent'
  UNION ALL SELECT 'expense_housing_mortgage', 'mortgage'
  UNION ALL SELECT 'expense_housing_utilities', 'utilities'
  UNION ALL SELECT 'expense_housing_gas', 'gas'
  UNION ALL SELECT 'expense_housing_property', 'property'
  UNION ALL SELECT 'expense_entertainment_movie', 'movie'
  UNION ALL SELECT 'expense_entertainment_games', 'game'
  UNION ALL SELECT 'expense_entertainment_travel', 'travel'
  UNION ALL SELECT 'expense_entertainment_party', 'party'
  UNION ALL SELECT 'expense_entertainment_sports', 'fitness'
  UNION ALL SELECT 'expense_entertainment_attraction_tickets', 'attraction-ticket'
  UNION ALL SELECT 'expense_accommodation_hotel', 'hotel'
  UNION ALL SELECT 'expense_accommodation_homestay', 'homestay'
  UNION ALL SELECT 'expense_accommodation_other', 'accommodation-other'
  UNION ALL SELECT 'expense_medical_medicine', 'medicine'
  UNION ALL SELECT 'expense_medical_outpatient', 'outpatient'
  UNION ALL SELECT 'expense_medical_hospital', 'hospital'
  UNION ALL SELECT 'expense_medical_healthcare', 'healthcare'
  UNION ALL SELECT 'expense_education_tuition', 'tuition'
  UNION ALL SELECT 'expense_education_books', 'books'
  UNION ALL SELECT 'expense_education_training', 'training'
  UNION ALL SELECT 'expense_education_exams', 'exams'
  UNION ALL SELECT 'expense_gift_cash', 'gift-money'
  UNION ALL SELECT 'expense_gift_present', 'present'
  UNION ALL SELECT 'expense_gift_red_packet', 'red-packet'
  UNION ALL SELECT 'expense_gift_treat', 'treat'
  UNION ALL SELECT 'expense_communication_phone', 'phone'
  UNION ALL SELECT 'expense_communication_internet', 'internet'
  UNION ALL SELECT 'expense_communication_delivery', 'delivery'
  UNION ALL SELECT 'expense_subscription_media', 'media'
  UNION ALL SELECT 'expense_subscription_membership', 'membership'
  UNION ALL SELECT 'expense_subscription_software', 'software'
  UNION ALL SELECT 'expense_subscription_cloud', 'cloud'
  UNION ALL SELECT 'expense_finance_fee', 'fee'
  UNION ALL SELECT 'expense_finance_interest', 'interest'
  UNION ALL SELECT 'expense_finance_insurance', 'insurance'
  UNION ALL SELECT 'expense_finance_tax', 'tax'
  UNION ALL SELECT 'expense_other_pet', 'pet'
  UNION ALL SELECT 'expense_other_charity', 'charity'
  UNION ALL SELECT 'expense_other_repair', 'repair'
  UNION ALL SELECT 'expense_other_loss', 'loss'
  UNION ALL SELECT 'expense_other_miscellaneous', 'miscellaneous'
) AS defaults ON defaults.systemKey = child.systemKey
JOIN category_icons AS icon ON icon.iconKey = defaults.iconKey AND icon.isEnabled = 1
SET child.iconId = icon.id
WHERE child.isSystemDefault = 1 AND (child.iconId IS NULL OR child.iconId = parent.iconId);

-- 统一业务图标。发布后端前执行；支持重复执行，不覆盖已迁移资源的后续维护。
SET NAMES utf8mb4;
CREATE TABLE IF NOT EXISTS icon_resources (
 id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
 resourceKey VARCHAR(128) NOT NULL, name VARCHAR(64) NOT NULL, svgContent MEDIUMTEXT NOT NULL,
 color VARCHAR(7) DEFAULT NULL, isEnabled TINYINT UNSIGNED NOT NULL DEFAULT 1,
 createdAt DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
 updatedAt DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
 UNIQUE KEY uk_icon_resource_key (resourceKey)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
CREATE TABLE IF NOT EXISTS icon_scene_options (
 id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
 scene VARCHAR(32) NOT NULL, iconKey VARCHAR(64) NOT NULL, resourceId BIGINT UNSIGNED NOT NULL,
 label VARCHAR(64) NOT NULL, groupKey VARCHAR(32) NOT NULL DEFAULT 'other',
 sortOrder INT UNSIGNED NOT NULL DEFAULT 0, isEnabled TINYINT UNSIGNED NOT NULL DEFAULT 1,
 isDefault TINYINT UNSIGNED NOT NULL DEFAULT 0, isSystemDefault TINYINT UNSIGNED NOT NULL DEFAULT 1,
 createdAt DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
 updatedAt DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
 UNIQUE KEY uk_icon_scene_key (scene, iconKey), KEY idx_icon_scene_enabled_sort (scene,isEnabled,sortOrder),
 CONSTRAINT fk_icon_option_resource FOREIGN KEY (resourceId) REFERENCES icon_resources(id),
 CONSTRAINT chk_icon_scene CHECK (scene IN ('category','account','member','expense-project','merchant'))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
CREATE TABLE IF NOT EXISTS account_icon_rules (
 optionId BIGINT UNSIGNED NOT NULL, accountType INT NOT NULL,
 accountSubType INT NOT NULL DEFAULT 0 COMMENT '0 表示一级类型规则', isDefault TINYINT UNSIGNED NOT NULL DEFAULT 0,
 PRIMARY KEY (optionId,accountType,accountSubType),
 CONSTRAINT fk_account_icon_option FOREIGN KEY (optionId) REFERENCES icon_scene_options(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
DROP PROCEDURE IF EXISTS migrate_business_icons;
DELIMITER $$
CREATE PROCEDURE migrate_business_icons()
BEGIN
 IF EXISTS (SELECT 1 FROM information_schema.tables WHERE table_schema = DATABASE() AND table_name = 'category_icons' AND table_type = 'BASE TABLE') THEN
  INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color,isEnabled)
  SELECT CONCAT('category:',iconKey),iconName,CASE iconKey
   WHEN 'bonus' THEN '<svg
  xmlns="http://www.w3.org/2000/svg"
  width="24"
  height="24"
  viewBox="0 0 24 24"
  fill="none"
  stroke="currentColor"
  stroke-width="2"
  stroke-linecap="round"
  stroke-linejoin="round"
>
  <path d="M8 3h8l-1.5 5h-5L8 3Z"/>
  <circle cx="12" cy="13" r="5"/>
  <path d="m12 10.2.9 1.8 2 .3-1.45 1.4.35 2-1.8-.95-1.8.95.35-2-1.45-1.4 2-.3.9-1.8Z"/>
</svg>'
   WHEN 'communication' THEN '<svg width="24" height="24" viewBox="0 0 24 24"
     fill="none" xmlns="http://www.w3.org/2000/svg">
  <rect x="6.5" y="2.5" width="11" height="19" rx="3"
        stroke="currentColor" stroke-width="2"/>
  <path d="M10 5H14"
        stroke="currentColor" stroke-width="2"
        stroke-linecap="round"/>
  <circle cx="12" cy="18" r="1" fill="currentColor"/>
</svg>'
   WHEN 'education' THEN '<svg width="24" height="24" viewBox="0 0 24 24"
     fill="none" xmlns="http://www.w3.org/2000/svg">
  <path d="M3 9L12 4.5L21 9L12 13.5L3 9Z"
        stroke="currentColor" stroke-width="2"
        stroke-linejoin="round"/>
  <path d="M6.5 11V15.5C6.5 17.2 9 18.5 12 18.5C15 18.5 17.5 17.2 17.5 15.5V11"
        stroke="currentColor" stroke-width="2"
        stroke-linecap="round"/>
  <path d="M21 9V14"
        stroke="currentColor" stroke-width="2"
        stroke-linecap="round"/>
</svg>'
   WHEN 'entertainment' THEN '<svg width="24" height="24" viewBox="0 0 24 24"
     fill="none" xmlns="http://www.w3.org/2000/svg">
  <path d="M8 8H16C18.76 8 21 10.24 21 13C21 15.76 18.76 18 16 18L13.5 15.5H10.5L8 18C5.24 18 3 15.76 3 13C3 10.24 5.24 8 8 8Z"
        stroke="currentColor" stroke-width="2"
        stroke-linejoin="round"/>
  <path d="M7.5 11V15M5.5 13H9.5"
        stroke="currentColor" stroke-width="2"
        stroke-linecap="round"/>
  <circle cx="16.5" cy="11.5" r="1" fill="currentColor"/>
  <circle cx="18.5" cy="13.5" r="1" fill="currentColor"/>
</svg>'
   WHEN 'finance' THEN '<svg width="24" height="24" viewBox="0 0 24 24"
     fill="none" xmlns="http://www.w3.org/2000/svg">
  <circle cx="12" cy="12" r="8.5"
          stroke="currentColor" stroke-width="2"/>
  <path d="M14.5 8.5H11C9.9 8.5 9 9.4 9 10.5C9 11.6 9.9 12.5 11 12.5H13C14.1 12.5 15 13.4 15 14.5C15 15.6 14.1 16.5 13 16.5H9.5"
        stroke="currentColor" stroke-width="2"
        stroke-linecap="round"/>
  <path d="M12 6.5V8.5M12 16.5V18.5"
        stroke="currentColor" stroke-width="2"
        stroke-linecap="round"/>
</svg>'
   WHEN 'food' THEN '<svg width="24" height="24" viewBox="0 0 24 24"
     fill="none" xmlns="http://www.w3.org/2000/svg">
  <path d="M6.5 3.5V10.2C6.5 11.75 7.75 13 9.3 13H9.5V20.5"
        stroke="currentColor" stroke-width="2"
        stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M4 3.5V8.5M9 3.5V8.5"
        stroke="currentColor" stroke-width="2"
        stroke-linecap="round"/>
  <path d="M16.5 3.5C18.43 3.5 20 5.07 20 7V11.5C20 13.43 18.43 15 16.5 15H15V20.5"
        stroke="currentColor" stroke-width="2"
        stroke-linecap="round" stroke-linejoin="round"/>
</svg>'
   WHEN 'gift-money' THEN '<svg
  xmlns="http://www.w3.org/2000/svg"
  width="24"
  height="24"
  viewBox="0 0 24 24"
  fill="none"
  stroke="currentColor"
  stroke-width="2"
  stroke-linecap="round"
  stroke-linejoin="round"
>
  <rect x="3" y="9" width="18" height="11" rx="2"/>
  <path d="M12 9v11"/>
  <path d="M3 13h18"/>
  <path d="M12 9H8.5A2.5 2.5 0 1 1 11 6.5L12 9Z"/>
  <path d="M12 9h3.5A2.5 2.5 0 1 0 13 6.5L12 9Z"/>
</svg>'
   WHEN 'gift' THEN '<svg width="24" height="24" viewBox="0 0 24 24"
     fill="none" xmlns="http://www.w3.org/2000/svg">
  <rect x="4" y="9" width="16" height="11" rx="2"
        stroke="currentColor" stroke-width="2"/>
  <path d="M3.5 9H20.5V6.5H3.5V9Z"
        stroke="currentColor" stroke-width="2"
        stroke-linejoin="round"/>
  <path d="M12 6.5V20"
        stroke="currentColor" stroke-width="2"/>
  <path d="M12 6.5C10.5 6.5 8 6 8 4.5C8 3.5 8.8 3 9.6 3C11.1 3 12 5 12 6.5Z"
        stroke="currentColor" stroke-width="2"
        stroke-linejoin="round"/>
  <path d="M12 6.5C13.5 6.5 16 6 16 4.5C16 3.5 15.2 3 14.4 3C12.9 3 12 5 12 6.5Z"
        stroke="currentColor" stroke-width="2"
        stroke-linejoin="round"/>
</svg>'
   WHEN 'housing' THEN '<svg width="24" height="24" viewBox="0 0 24 24"
     fill="none" xmlns="http://www.w3.org/2000/svg">
  <path d="M3.5 11L12 4L20.5 11"
        stroke="currentColor" stroke-width="2"
        stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M5.5 10V20H18.5V10"
        stroke="currentColor" stroke-width="2"
        stroke-linejoin="round"/>
  <path d="M9.5 20V14H14.5V20"
        stroke="currentColor" stroke-width="2"
        stroke-linejoin="round"/>
</svg>'
   WHEN 'investment' THEN '<svg
  xmlns="http://www.w3.org/2000/svg"
  width="24"
  height="24"
  viewBox="0 0 24 24"
  fill="none"
  stroke="currentColor"
  stroke-width="2"
  stroke-linecap="round"
  stroke-linejoin="round"
>
  <path d="M4 18V6"/>
  <path d="M4 18h16"/>
  <path d="m7 14 4-4 3 3 5-6"/>
  <path d="M15.5 7H19v3.5"/>
</svg>'
   WHEN 'medical' THEN '<svg width="24" height="24" viewBox="0 0 24 24"
     fill="none" xmlns="http://www.w3.org/2000/svg">
  <path d="M12 20C12 20 4.5 15.55 4.5 9.5C4.5 6.74 6.24 5 8.5 5C10.04 5 11.23 5.86 12 7C12.77 5.86 13.96 5 15.5 5C17.76 5 19.5 6.74 19.5 9.5C19.5 15.55 12 20 12 20Z"
        stroke="currentColor" stroke-width="2"
        stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M9 11.5H15M12 8.5V14.5"
        stroke="currentColor" stroke-width="2"
        stroke-linecap="round"/>
</svg>'
   WHEN 'other' THEN '<svg width="24" height="24" viewBox="0 0 24 24"
     fill="none" xmlns="http://www.w3.org/2000/svg">
  <circle cx="5" cy="12" r="1.5" fill="currentColor"/>
  <circle cx="12" cy="12" r="1.5" fill="currentColor"/>
  <circle cx="19" cy="12" r="1.5" fill="currentColor"/>
</svg>'
   WHEN 'part-time' THEN '<svg
  xmlns="http://www.w3.org/2000/svg"
  width="24"
  height="24"
  viewBox="0 0 24 24"
  fill="none"
  stroke="currentColor"
  stroke-width="2"
  stroke-linecap="round"
  stroke-linejoin="round"
>
  <rect x="3" y="7" width="18" height="12" rx="3"/>
  <path d="M9 7V5.5A1.5 1.5 0 0 1 10.5 4h3A1.5 1.5 0 0 1 15 5.5V7"/>
  <path d="M3 11.5c2.8 1.4 5.8 2.1 9 2.1s6.2-.7 9-2.1"/>
  <path d="M10.5 13.5h3"/>
</svg>'
   WHEN 'salary' THEN '<svg
  xmlns="http://www.w3.org/2000/svg"
  width="24"
  height="24"
  viewBox="0 0 24 24"
  fill="none"
  stroke="currentColor"
  stroke-width="2"
  stroke-linecap="round"
  stroke-linejoin="round"
>
  <path d="M4 7.5A2.5 2.5 0 0 1 6.5 5H18a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H6.5A2.5 2.5 0 0 1 4 16.5v-9Z"/>
  <path d="M4.5 8H18"/>
  <path d="M14.5 11.5h5.5v4h-5.5a2 2 0 0 1 0-4Z"/>
  <circle cx="16" cy="13.5" r=".75" fill="currentColor" stroke="none"/>
</svg>'
   WHEN 'shopping' THEN '<svg width="24" height="24" viewBox="0 0 24 24"
     fill="none" xmlns="http://www.w3.org/2000/svg">
  <path d="M5 8.5H19L18 20H6L5 8.5Z"
        stroke="currentColor" stroke-width="2"
        stroke-linejoin="round"/>
  <path d="M8.5 9V7C8.5 5.07 10.07 3.5 12 3.5C13.93 3.5 15.5 5.07 15.5 7V9"
        stroke="currentColor" stroke-width="2"
        stroke-linecap="round"/>
</svg>'
   WHEN 'subscription' THEN '<svg width="24" height="24" viewBox="0 0 24 24"
     fill="none" xmlns="http://www.w3.org/2000/svg">
  <rect x="3.5" y="5" width="17" height="14" rx="3"
        stroke="currentColor" stroke-width="2"/>
  <path d="M10 9L15 12L10 15V9Z"
        stroke="currentColor" stroke-width="2"
        stroke-linejoin="round"/>
</svg>'
   WHEN 'transport' THEN '<svg width="24" height="24" viewBox="0 0 24 24"
     fill="none" xmlns="http://www.w3.org/2000/svg">
  <path d="M5.5 16.5H18.5C19.33 16.5 20 15.83 20 15V10.8L18.45 6.9C18.22 6.34 17.68 6 17.08 6H6.92C6.32 6 5.78 6.34 5.55 6.9L4 10.8V15C4 15.83 4.67 16.5 5.5 16.5Z"
        stroke="currentColor" stroke-width="2"
        stroke-linejoin="round"/>
  <path d="M6 10.5H18M7 19V16.5M17 19V16.5"
        stroke="currentColor" stroke-width="2"
        stroke-linecap="round"/>
  <circle cx="7.5" cy="13.5" r="1" fill="currentColor"/>
  <circle cx="16.5" cy="13.5" r="1" fill="currentColor"/>
</svg>'
   ELSE svgContent END,color,isEnabled FROM category_icons;
  INSERT IGNORE INTO icon_scene_options (id,scene,iconKey,resourceId,label,groupKey,sortOrder,isEnabled,isDefault,isSystemDefault)
  SELECT c.id,'category',c.iconKey,r.id,c.iconName,c.groupKey,c.id,c.isEnabled,c.iconKey='other',c.isSystemDefault
  FROM category_icons c JOIN icon_resources r ON r.resourceKey=CONCAT('category:',c.iconKey);
  IF EXISTS (SELECT 1 FROM information_schema.table_constraints WHERE constraint_schema=DATABASE() AND table_name='categories' AND constraint_name='fk_categories_icon') THEN
   ALTER TABLE categories DROP FOREIGN KEY fk_categories_icon;
  END IF;
  ALTER TABLE categories ADD CONSTRAINT fk_categories_icon FOREIGN KEY (iconId) REFERENCES icon_scene_options(id);
  DROP TABLE category_icons;
 END IF;
END$$
DELIMITER ;
CALL migrate_business_icons();
DROP PROCEDURE migrate_business_icons;
CREATE OR REPLACE VIEW category_icon_resources AS
 SELECT o.id,o.iconKey,o.label iconName,o.groupKey,r.svgContent,r.color,o.isSystemDefault,o.isDefault,
 (o.isEnabled AND r.isEnabled) isEnabled,o.sortOrder,GREATEST(o.updatedAt,r.updatedAt) updatedAt,o.createdAt
 FROM icon_scene_options o JOIN icon_resources r ON r.id=o.resourceId WHERE o.scene='category';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('account:cash','现金','<svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="3" y="6" width="18" height="12" rx="3"></rect><path d="M7 9.5a2 2 0 0 1-2 2"></path><path d="M17 9.5a2 2 0 0 0 2 2"></path><path d="M7 14.5a2 2 0 0 0-2-2"></path><path d="M17 14.5a2 2 0 0 1 2-2"></path><circle cx="12" cy="12" r="2.4"></circle></svg>','#5BC982');
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,groupKey,sortOrder,isDefault) SELECT 'account','cash',id,'现金','wallet',1,1 FROM icon_resources WHERE resourceKey='account:cash';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('account:credit-card','信用卡','<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-credit-card" aria-hidden="true"><rect width="20" height="14" x="2" y="5" rx="2"></rect><line x1="2" x2="22" y1="10" y2="10"></line></svg>',NULL);
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,groupKey,sortOrder,isDefault) SELECT 'account','credit-card',id,'信用卡','card',2,0 FROM icon_resources WHERE resourceKey='account:credit-card';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('account:consumer-credit','消费信贷','<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-hand-coins" aria-hidden="true"><path d="M11 15h2a2 2 0 1 0 0-4h-3c-.6 0-1.1.2-1.4.6L3 17"></path><path d="m7 21 1.6-1.4c.3-.4.8-.6 1.4-.6h4c1.1 0 2.1-.4 2.8-1.2l4.6-4.4a2 2 0 0 0-2.75-2.91l-4.2 3.9"></path><path d="m2 16 6 6"></path><circle cx="16" cy="9" r="2.9"></circle><circle cx="6" cy="5" r="3"></circle></svg>',NULL);
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,groupKey,sortOrder,isDefault) SELECT 'account','consumer-credit',id,'消费信贷','wallet',3,0 FROM icon_resources WHERE resourceKey='account:consumer-credit';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('account:bank-card','银行卡','<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-landmark" aria-hidden="true"><path d="M10 18v-7"></path><path d="M11.119 2.205a2 2 0 0 1 1.762 0l7.84 3.846A.5.5 0 0 1 20.5 7h-17a.5.5 0 0 1-.22-.949z"></path><path d="M14 18v-7"></path><path d="M18 18v-7"></path><path d="M3 22h18"></path><path d="M6 18v-7"></path></svg>','#E63343');
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,groupKey,sortOrder,isDefault) SELECT 'account','bank-card',id,'银行卡','card',4,0 FROM icon_resources WHERE resourceKey='account:bank-card';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('account:savings','储蓄','<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-piggy-bank" aria-hidden="true"><path d="M11 17h3v2a1 1 0 0 0 1 1h2a1 1 0 0 0 1-1v-3a3.16 3.16 0 0 0 2-2h1a1 1 0 0 0 1-1v-2a1 1 0 0 0-1-1h-1a5 5 0 0 0-2-4V3a4 4 0 0 0-3.2 1.6l-.3.4H11a6 6 0 0 0-6 6v1a5 5 0 0 0 2 4v3a1 1 0 0 0 1 1h2a1 1 0 0 0 1-1z"></path><path d="M16 10h.01"></path><path d="M2 8v1a2 2 0 0 0 2 2h1"></path></svg>','#F39A5A');
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,groupKey,sortOrder,isDefault) SELECT 'account','savings',id,'储蓄','wallet',5,0 FROM icon_resources WHERE resourceKey='account:savings';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('account:wallet','钱包','<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-wallet-cards" aria-hidden="true"><path d="M3 11h3.75a2 2 0 0 1 1.6.8l.45.6a4 4 0 0 0 6.4 0l.45-.6a2 2 0 0 1 1.6-.8H21"></path><path d="M3 7h18"></path><rect x="3" y="3" width="18" height="18" rx="2"></rect></svg>','#3B82F6');
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,groupKey,sortOrder,isDefault) SELECT 'account','wallet',id,'钱包','wallet',6,0 FROM icon_resources WHERE resourceKey='account:wallet';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('account:wechat','微信','<svg width="24" height="24" viewBox="0 0 24 24" fill="none" aria-hidden="true"><path d="M9.00121 14.2783C8.90179 14.3284 8.78998 14.3572 8.67104 14.3572C8.39631 14.3572 8.1572 14.2058 8.03145 13.9822L5.98105 9.48243C5.95937 9.43474 5.94574 9.38084 5.94574 9.32818C5.94574 9.12562 6.1099 8.96147 6.31246 8.96147C6.39485 8.96147 6.47073 8.98841 6.53205 9.03425L8.89497 10.7167C9.0678 10.8297 9.27408 10.896 9.49584 10.896C9.6281 10.896 9.75447 10.8713 9.87186 10.8285L20.9852 5.88214C18.9934 3.5344 15.7127 2 12 2C5.92468 2 1 6.10391 1 11.1667C1 13.9292 2.48174 16.4154 4.80067 18.096C4.98682 18.2289 5.10855 18.4469 5.10855 18.6931C5.10855 18.7746 5.0912 18.8492 5.06983 18.9267C4.88461 19.6177 4.5882 20.724 4.57426 20.7761C4.55134 20.8625 4.51511 20.9529 4.51511 21.044C4.51511 21.2462 4.67926 21.4107 4.88213 21.4107C4.96142 21.4107 5.02647 21.381 5.09368 21.3423L7.50182 19.9522C7.68301 19.8475 7.87473 19.7828 8.08596 19.7828C8.19839 19.7828 8.30711 19.8001 8.40932 19.8314C9.53301 20.1544 10.745 20.3341 12 20.3341C18.075 20.3341 23 16.2299 23 11.1667C23 9.63327 22.5459 8.18932 21.7472 6.91912L9.08143 14.2318L9.00121 14.2783Z" fill="currentColor"></path></svg>','#07C160');
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,groupKey,sortOrder,isDefault) SELECT 'account','wechat',id,'微信','wallet',7,0 FROM icon_resources WHERE resourceKey='account:wechat';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('account:alipay','支付宝','<svg width="24" height="24" viewBox="0 0 24 24" fill="none" aria-hidden="true"><path d="M1.59229 4.99313V19.007C1.59229 20.8311 3.08352 22.3106 4.92669 22.3106H19.0739C20.9157 22.3106 22.4075 20.8311 22.4075 19.007V18.8636C22.3455 18.838 16.9979 16.6282 14.2798 15.3334C12.446 17.5691 10.0808 18.9254 7.62498 18.9254C3.47231 18.9254 2.06212 15.3249 4.02841 12.9547C4.45713 12.438 5.18646 11.9444 6.31839 11.6681C8.08911 11.2371 10.9071 11.9372 13.5484 12.8007C14.0235 11.9336 14.4232 10.9787 14.7209 9.96195H6.58145V9.14532H10.7785V7.68083H5.69513V6.86366H10.7785V4.77467C10.7785 4.77467 10.7785 4.4228 11.1384 4.4228H13.1901V6.86359H18.2154V7.68097H13.1901V9.14532H17.2921C16.8996 10.7384 16.3036 12.2048 15.5554 13.4921C15.9967 13.6503 16.422 13.8055 16.8243 13.9524C17.5569 14.2198 18.2131 14.4594 18.7507 14.6377C21.5287 15.5586 22.3073 15.6712 22.4077 15.6829V4.99319C22.4077 3.16769 20.9158 1.68903 19.0741 1.68903L4.92669 1.68896C3.08352 1.68896 1.59229 3.16762 1.59229 4.99313Z" fill="currentColor"></path><path d="M6.67164 12.8911C6.85201 12.8735 7.03108 12.8639 7.20932 12.8619C8.93241 12.8421 10.5729 13.5253 12.4777 14.4461C11.0003 16.355 9.11958 17.5472 7.23729 17.5472C3.99926 17.5472 3.04172 15.0203 4.64156 13.638C5.17532 13.1702 6.15163 12.9429 6.67164 12.8911Z" fill="currentColor"></path></svg>','#1484E6');
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,groupKey,sortOrder,isDefault) SELECT 'account','alipay',id,'支付宝','wallet',8,0 FROM icon_resources WHERE resourceKey='account:alipay';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('account:paypal','PayPal','<svg width="24" height="24" viewBox="0 0 24 24" fill="none" aria-hidden="true"><path d="M8.1 3.5h5.5c3.7 0 5.8 1.9 5.3 5-.5 3.5-3 5.2-6.4 5.2h-2.1l-.8 4.8H6.1L8.1 3.5Z" fill="currentColor" opacity=".42"></path><path d="M6.7 5.5h5.4c3.3 0 5.1 1.6 4.7 4.3-.4 3-2.6 4.5-5.6 4.5H9.3l-1 6.2H4.8L6.7 5.5Z" fill="currentColor"></path><path d="M9.8 8.4h2.3c1.2 0 1.8.5 1.6 1.5-.2 1.1-.9 1.6-2.1 1.6H9.3l.5-3.1Z" fill="white"></path></svg>','#0070E0');
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,groupKey,sortOrder,isDefault) SELECT 'account','paypal',id,'PayPal','wallet',9,0 FROM icon_resources WHERE resourceKey='account:paypal';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('account:stored-value-card','储值卡','<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-badge-dollar-sign" aria-hidden="true"><path d="M3.85 8.62a4 4 0 0 1 4.78-4.77 4 4 0 0 1 6.74 0 4 4 0 0 1 4.78 4.78 4 4 0 0 1 0 6.74 4 4 0 0 1-4.77 4.78 4 4 0 0 1-6.75 0 4 4 0 0 1-4.78-4.77 4 4 0 0 1 0-6.76Z"></path><path d="M16 8h-6a2 2 0 1 0 0 4h4a2 2 0 1 1 0 4H8"></path><path d="M12 18V6"></path></svg>','#F39A5A');
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,groupKey,sortOrder,isDefault) SELECT 'account','stored-value-card',id,'储值卡','card',10,0 FROM icon_resources WHERE resourceKey='account:stored-value-card';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('account:voucher','现金券','<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-ticket" aria-hidden="true"><path d="M2 9a3 3 0 0 1 0 6v2a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2v-2a3 3 0 0 1 0-6V7a2 2 0 0 0-2-2H4a2 2 0 0 0-2 2Z"></path><path d="M13 5v2"></path><path d="M13 17v2"></path><path d="M13 11v2"></path></svg>','#F97316');
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,groupKey,sortOrder,isDefault) SELECT 'account','voucher',id,'现金券','wallet',11,0 FROM icon_resources WHERE resourceKey='account:voucher';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('account:coins','其他资金','<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-coins" aria-hidden="true"><path d="M13.744 17.736a6 6 0 1 1-7.48-7.48"></path><path d="M15 6h1v4"></path><path d="m6.134 14.768.866-.5 2 3.464"></path><circle cx="16" cy="8" r="6"></circle></svg>','#F39A5A');
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,groupKey,sortOrder,isDefault) SELECT 'account','coins',id,'其他资金','wallet',12,0 FROM icon_resources WHERE resourceKey='account:coins';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('member:user','本人','<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-user-round" aria-hidden="true"><circle cx="12" cy="8" r="5"></circle><path d="M20 21a8 8 0 0 0-16 0"></path></svg>',NULL);
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,sortOrder,isDefault) SELECT 'member','user',id,'本人',1,1 FROM icon_resources WHERE resourceKey='member:user';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('member:woman','女性','<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-venus" aria-hidden="true"><path d="M12 15v7"></path><path d="M9 19h6"></path><circle cx="12" cy="9" r="6"></circle></svg>',NULL);
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,sortOrder,isDefault) SELECT 'member','woman',id,'女性',2,0 FROM icon_resources WHERE resourceKey='member:woman';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('member:man','男性','<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-mars" aria-hidden="true"><path d="M16 3h5v5"></path><path d="m21 3-6.75 6.75"></path><circle cx="10" cy="14" r="6"></circle></svg>',NULL);
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,sortOrder,isDefault) SELECT 'member','man',id,'男性',3,0 FROM icon_resources WHERE resourceKey='member:man';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('member:child','子女','<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-face-slightly-smiling" aria-hidden="true"><path d="M15 10V9"></path><path d="M16.472 15a6 6 0 01-8.943 0"></path><path d="M9 10V9"></path><circle cx="12" cy="12" r="10"></circle></svg>',NULL);
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,sortOrder,isDefault) SELECT 'member','child',id,'子女',4,0 FROM icon_resources WHERE resourceKey='member:child';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('member:parents','父母','<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-users-round" aria-hidden="true"><path d="M18 21a8 8 0 0 0-16 0"></path><circle cx="10" cy="8" r="5"></circle><path d="M22 20c0-3.37-2-6.5-4-8a5 5 0 0 0-.45-8.3"></path></svg>',NULL);
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,sortOrder,isDefault) SELECT 'member','parents',id,'父母',5,0 FROM icon_resources WHERE resourceKey='member:parents';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('member:family','家庭','<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-house" aria-hidden="true"><path d="M15 21v-8a1 1 0 0 0-1-1h-4a1 1 0 0 0-1 1v8"></path><path d="M3 10a2 2 0 0 1 .709-1.528l7-6a2 2 0 0 1 2.582 0l7 6A2 2 0 0 1 21 10v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"></path></svg>',NULL);
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,sortOrder,isDefault) SELECT 'member','family',id,'家庭',6,0 FROM icon_resources WHERE resourceKey='member:family';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('member:heart','爱心','<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-heart" aria-hidden="true"><path d="M2 9.5a5.5 5.5 0 0 1 9.591-3.676.56.56 0 0 0 .818 0A5.49 5.49 0 0 1 22 9.5c0 2.29-1.5 4-3 5.5l-5.492 5.313a2 2 0 0 1-3 .019L5 15c-1.5-1.5-3-3.2-3-5.5"></path></svg>',NULL);
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,sortOrder,isDefault) SELECT 'member','heart',id,'爱心',7,0 FROM icon_resources WHERE resourceKey='member:heart';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('member:baby','宝宝','<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-baby" aria-hidden="true"><path d="M10 16c.5.3 1.2.5 2 .5s1.5-.2 2-.5"></path><path d="M15 12h.01"></path><path d="M19.38 6.813A9 9 0 0 1 20.8 10.2a2 2 0 0 1 0 3.6 9 9 0 0 1-17.6 0 2 2 0 0 1 0-3.6A9 9 0 0 1 12 3c2 0 3.5 1.1 3.5 2.5s-.9 2.5-2 2.5c-.8 0-1.5-.4-1.5-1"></path><path d="M9 12h.01"></path></svg>',NULL);
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,sortOrder,isDefault) SELECT 'member','baby',id,'宝宝',8,0 FROM icon_resources WHERE resourceKey='member:baby';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('member:friend','朋友','<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-handshake" aria-hidden="true"><path d="m11 17 2 2a1 1 0 1 0 3-3"></path><path d="m14 14 2.5 2.5a1 1 0 1 0 3-3l-3.88-3.88a3 3 0 0 0-4.24 0l-.88.88a1 1 0 1 1-3-3l2.81-2.81a5.79 5.79 0 0 1 7.06-.87l.47.28a2 2 0 0 0 1.42.25L21 4"></path><path d="m21 3 1 11h-2"></path><path d="M3 3 2 14l6.5 6.5a1 1 0 1 0 3-3"></path><path d="M3 4h8"></path></svg>',NULL);
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,sortOrder,isDefault) SELECT 'member','friend',id,'朋友',9,0 FROM icon_resources WHERE resourceKey='member:friend';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('expense-project:folder','项目','<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-folder" aria-hidden="true"><path d="M20 20a2 2 0 0 0 2-2V8a2 2 0 0 0-2-2h-7.9a2 2 0 0 1-1.69-.9L9.6 3.9A2 2 0 0 0 7.93 3H4a2 2 0 0 0-2 2v13a2 2 0 0 0 2 2Z"></path></svg>',NULL);
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,sortOrder,isDefault) SELECT 'expense-project','folder',id,'项目',1,1 FROM icon_resources WHERE resourceKey='expense-project:folder';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('expense-project:plane','旅行','<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-plane" aria-hidden="true"><path d="M17.8 19.2 16 11l3.5-3.5C21 6 21.5 4 21 3c-1-.5-3 0-4.5 1.5L13 8 4.8 6.2c-.5-.1-.9.1-1.1.5l-.3.5c-.2.5-.1 1 .3 1.3L9 12l-2 3H4l-1 1 3 2 2 3 1-1v-3l3-2 3.5 5.3c.3.4.8.5 1.3.3l.5-.2c.4-.3.6-.7.5-1.2z"></path></svg>',NULL);
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,sortOrder,isDefault) SELECT 'expense-project','plane',id,'旅行',2,0 FROM icon_resources WHERE resourceKey='expense-project:plane';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('expense-project:luggage','出行','<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-luggage" aria-hidden="true"><path d="M6 20a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h12a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2"></path><path d="M8 18V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v14"></path><path d="M10 20h4"></path><circle cx="16" cy="20" r="2"></circle><circle cx="8" cy="20" r="2"></circle></svg>',NULL);
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,sortOrder,isDefault) SELECT 'expense-project','luggage',id,'出行',3,0 FROM icon_resources WHERE resourceKey='expense-project:luggage';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('expense-project:house','居家','<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-house" aria-hidden="true"><path d="M15 21v-8a1 1 0 0 0-1-1h-4a1 1 0 0 0-1 1v8"></path><path d="M3 10a2 2 0 0 1 .709-1.528l7-6a2 2 0 0 1 2.582 0l7 6A2 2 0 0 1 21 10v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"></path></svg>',NULL);
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,sortOrder,isDefault) SELECT 'expense-project','house',id,'居家',4,0 FROM icon_resources WHERE resourceKey='expense-project:house';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('expense-project:hammer','装修','<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-hammer" aria-hidden="true"><path d="m15 12-9.373 9.373a1 1 0 0 1-3.001-3L12 9"></path><path d="m18 15 4-4"></path><path d="m21.5 11.5-1.914-1.914A2 2 0 0 1 19 8.172v-.344a2 2 0 0 0-.586-1.414l-1.657-1.657A6 6 0 0 0 12.516 3H9l1.243 1.243A6 6 0 0 1 12 8.485V10l2 2h1.172a2 2 0 0 1 1.414.586L18.5 14.5"></path></svg>',NULL);
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,sortOrder,isDefault) SELECT 'expense-project','hammer',id,'装修',5,0 FROM icon_resources WHERE resourceKey='expense-project:hammer';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('expense-project:heart','心愿','<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-heart" aria-hidden="true"><path d="M2 9.5a5.5 5.5 0 0 1 9.591-3.676.56.56 0 0 0 .818 0A5.49 5.49 0 0 1 22 9.5c0 2.29-1.5 4-3 5.5l-5.492 5.313a2 2 0 0 1-3 .019L5 15c-1.5-1.5-3-3.2-3-5.5"></path></svg>',NULL);
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,sortOrder,isDefault) SELECT 'expense-project','heart',id,'心愿',6,0 FROM icon_resources WHERE resourceKey='expense-project:heart';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('expense-project:gift','礼物','<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-gift" aria-hidden="true"><path d="M12 7v14"></path><path d="M20 11v8a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2v-8"></path><path d="M7.5 7a1 1 0 0 1 0-5A4.8 8 0 0 1 12 7a4.8 8 0 0 1 4.5-5 1 1 0 0 1 0 5"></path><rect x="3" y="7" width="18" height="4" rx="1"></rect></svg>',NULL);
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,sortOrder,isDefault) SELECT 'expense-project','gift',id,'礼物',7,0 FROM icon_resources WHERE resourceKey='expense-project:gift';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('expense-project:shopping-bag','购物','<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-shopping-bag" aria-hidden="true"><path d="M16 10a4 4 0 0 1-8 0"></path><path d="M3.103 6.034h17.794"></path><path d="M3.4 5.467a2 2 0 0 0-.4 1.2V20a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2V6.667a2 2 0 0 0-.4-1.2l-2-2.667A2 2 0 0 0 17 2H7a2 2 0 0 0-1.6.8z"></path></svg>',NULL);
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,sortOrder,isDefault) SELECT 'expense-project','shopping-bag',id,'购物',8,0 FROM icon_resources WHERE resourceKey='expense-project:shopping-bag';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('merchant:store','商店','<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-store" aria-hidden="true"><path d="M15 21v-5a1 1 0 0 0-1-1h-4a1 1 0 0 0-1 1v5"></path><path d="M17.774 10.31a1.12 1.12 0 0 0-1.549 0 2.5 2.5 0 0 1-3.451 0 1.12 1.12 0 0 0-1.548 0 2.5 2.5 0 0 1-3.452 0 1.12 1.12 0 0 0-1.549 0 2.5 2.5 0 0 1-3.77-3.248l2.889-4.184A2 2 0 0 1 7 2h10a2 2 0 0 1 1.653.873l2.895 4.192a2.5 2.5 0 0 1-3.774 3.244"></path><path d="M4 10.95V19a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-8.05"></path></svg>',NULL);
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,sortOrder,isDefault) SELECT 'merchant','store',id,'商店',1,1 FROM icon_resources WHERE resourceKey='merchant:store';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('merchant:shopping-cart','超市','<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-shopping-cart" aria-hidden="true"><path d="m2.05 2.05 1.099-.028a1 1 0 0 1 1.008.815l2.69 14.347A1 1 0 0 0 7.83 18H18"></path><path d="M4.563 5h16.435a1 1 0 0 1 .981 1.204l-1.026 6.226A2 2 0 0 1 18.962 14H6.25"></path><circle cx="18" cy="20" r="2"></circle><circle cx="8" cy="20" r="2"></circle></svg>',NULL);
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,sortOrder,isDefault) SELECT 'merchant','shopping-cart',id,'超市',2,0 FROM icon_resources WHERE resourceKey='merchant:shopping-cart';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('merchant:shopping-bag','购物','<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-shopping-bag" aria-hidden="true"><path d="M16 10a4 4 0 0 1-8 0"></path><path d="M3.103 6.034h17.794"></path><path d="M3.4 5.467a2 2 0 0 0-.4 1.2V20a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2V6.667a2 2 0 0 0-.4-1.2l-2-2.667A2 2 0 0 0 17 2H7a2 2 0 0 0-1.6.8z"></path></svg>',NULL);
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,sortOrder,isDefault) SELECT 'merchant','shopping-bag',id,'购物',3,0 FROM icon_resources WHERE resourceKey='merchant:shopping-bag';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('merchant:package','包裹','<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-package" aria-hidden="true"><path d="M11 21.73a2 2 0 0 0 2 0l7-4A2 2 0 0 0 21 16V8a2 2 0 0 0-1-1.73l-7-4a2 2 0 0 0-2 0l-7 4A2 2 0 0 0 3 8v8a2 2 0 0 0 1 1.73z"></path><path d="M12 22V12"></path><polyline points="3.29 7 12 12 20.71 7"></polyline><path d="m7.5 4.27 9 5.15"></path></svg>',NULL);
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,sortOrder,isDefault) SELECT 'merchant','package',id,'包裹',4,0 FROM icon_resources WHERE resourceKey='merchant:package';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('merchant:globe','海淘','<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-globe" aria-hidden="true"><circle cx="12" cy="12" r="10"></circle><path d="M12 2a14.5 14.5 0 0 0 0 20 14.5 14.5 0 0 0 0-20"></path><path d="M2 12h20"></path></svg>',NULL);
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,sortOrder,isDefault) SELECT 'merchant','globe',id,'海淘',5,0 FROM icon_resources WHERE resourceKey='merchant:globe';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('merchant:gift','礼品','<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-gift" aria-hidden="true"><path d="M12 7v14"></path><path d="M20 11v8a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2v-8"></path><path d="M7.5 7a1 1 0 0 1 0-5A4.8 8 0 0 1 12 7a4.8 8 0 0 1 4.5-5 1 1 0 0 1 0 5"></path><rect x="3" y="7" width="18" height="4" rx="1"></rect></svg>',NULL);
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,sortOrder,isDefault) SELECT 'merchant','gift',id,'礼品',6,0 FROM icon_resources WHERE resourceKey='merchant:gift';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('merchant:tags','折扣','<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-tags" aria-hidden="true"><path d="M13.172 2a2 2 0 0 1 1.414.586l6.71 6.71a2.4 2.4 0 0 1 0 3.408l-4.592 4.592a2.4 2.4 0 0 1-3.408 0l-6.71-6.71A2 2 0 0 1 6 9.172V3a1 1 0 0 1 1-1z"></path><path d="M2 7v6.172a2 2 0 0 0 .586 1.414l6.71 6.71a2.4 2.4 0 0 0 3.191.193"></path><circle cx="10.5" cy="6.5" r=".5" fill="currentColor"></circle></svg>',NULL);
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,sortOrder,isDefault) SELECT 'merchant','tags',id,'折扣',7,0 FROM icon_resources WHERE resourceKey='merchant:tags';
INSERT IGNORE INTO icon_resources (resourceKey,name,svgContent,color) VALUES ('merchant:building','商场','<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" class="lucide lucide-building" aria-hidden="true"><path d="M12 10h.01"></path><path d="M12 14h.01"></path><path d="M12 6h.01"></path><path d="M16 10h.01"></path><path d="M16 14h.01"></path><path d="M16 6h.01"></path><path d="M8 10h.01"></path><path d="M8 14h.01"></path><path d="M8 6h.01"></path><path d="M9 22v-3a1 1 0 0 1 1-1h4a1 1 0 0 1 1 1v3"></path><rect x="4" y="2" width="16" height="20" rx="2"></rect></svg>',NULL);
INSERT IGNORE INTO icon_scene_options (scene,iconKey,resourceId,label,sortOrder,isDefault) SELECT 'merchant','building',id,'商场',8,0 FROM icon_resources WHERE resourceKey='merchant:building';
INSERT IGNORE INTO account_icon_rules (optionId,accountType,accountSubType,isDefault) SELECT id,1,0,1 FROM icon_scene_options WHERE scene='account' AND iconKey='cash';
INSERT IGNORE INTO account_icon_rules (optionId,accountType,accountSubType,isDefault) SELECT id,10,0,1 FROM icon_scene_options WHERE scene='account' AND iconKey='credit-card';
INSERT IGNORE INTO account_icon_rules (optionId,accountType,accountSubType,isDefault) SELECT id,10,0,0 FROM icon_scene_options WHERE scene='account' AND iconKey='consumer-credit';
INSERT IGNORE INTO account_icon_rules (optionId,accountType,accountSubType,isDefault) SELECT id,20,0,1 FROM icon_scene_options WHERE scene='account' AND iconKey='bank-card';
INSERT IGNORE INTO account_icon_rules (optionId,accountType,accountSubType,isDefault) SELECT id,20,0,0 FROM icon_scene_options WHERE scene='account' AND iconKey='savings';
INSERT IGNORE INTO account_icon_rules (optionId,accountType,accountSubType,isDefault) SELECT id,99,0,0 FROM icon_scene_options WHERE scene='account' AND iconKey='savings';
INSERT IGNORE INTO account_icon_rules (optionId,accountType,accountSubType,isDefault) SELECT id,30,0,1 FROM icon_scene_options WHERE scene='account' AND iconKey='wallet';
INSERT IGNORE INTO account_icon_rules (optionId,accountType,accountSubType,isDefault) SELECT id,99,0,0 FROM icon_scene_options WHERE scene='account' AND iconKey='wallet';
INSERT IGNORE INTO account_icon_rules (optionId,accountType,accountSubType,isDefault) SELECT id,30,0,0 FROM icon_scene_options WHERE scene='account' AND iconKey='wechat';
INSERT IGNORE INTO account_icon_rules (optionId,accountType,accountSubType,isDefault) SELECT id,30,0,0 FROM icon_scene_options WHERE scene='account' AND iconKey='alipay';
INSERT IGNORE INTO account_icon_rules (optionId,accountType,accountSubType,isDefault) SELECT id,30,0,0 FROM icon_scene_options WHERE scene='account' AND iconKey='paypal';
INSERT IGNORE INTO account_icon_rules (optionId,accountType,accountSubType,isDefault) SELECT id,30,0,0 FROM icon_scene_options WHERE scene='account' AND iconKey='stored-value-card';
INSERT IGNORE INTO account_icon_rules (optionId,accountType,accountSubType,isDefault) SELECT id,30,0,0 FROM icon_scene_options WHERE scene='account' AND iconKey='voucher';
INSERT IGNORE INTO account_icon_rules (optionId,accountType,accountSubType,isDefault) SELECT id,99,0,1 FROM icon_scene_options WHERE scene='account' AND iconKey='coins';
INSERT IGNORE INTO account_icon_rules (optionId,accountType,accountSubType,isDefault) SELECT id,10,201,1 FROM icon_scene_options WHERE scene='account' AND iconKey='credit-card';
INSERT IGNORE INTO account_icon_rules (optionId,accountType,accountSubType,isDefault) SELECT id,10,202,1 FROM icon_scene_options WHERE scene='account' AND iconKey='consumer-credit';
INSERT IGNORE INTO account_icon_rules (optionId,accountType,accountSubType,isDefault) SELECT id,20,301,1 FROM icon_scene_options WHERE scene='account' AND iconKey='bank-card';
INSERT IGNORE INTO account_icon_rules (optionId,accountType,accountSubType,isDefault) SELECT id,20,302,1 FROM icon_scene_options WHERE scene='account' AND iconKey='savings';
INSERT IGNORE INTO account_icon_rules (optionId,accountType,accountSubType,isDefault) SELECT id,30,401,1 FROM icon_scene_options WHERE scene='account' AND iconKey='wallet';
INSERT IGNORE INTO account_icon_rules (optionId,accountType,accountSubType,isDefault) SELECT id,30,402,1 FROM icon_scene_options WHERE scene='account' AND iconKey='voucher';
INSERT IGNORE INTO account_icon_rules (optionId,accountType,accountSubType,isDefault) SELECT id,30,403,1 FROM icon_scene_options WHERE scene='account' AND iconKey='stored-value-card';

-- 账户专属图标：19 个新增图标，现金、微信、支付宝、PayPal 复用原目录。
-- 前置：已执行 2026-10-26-unify-business-icons.sql；MySQL 8，目标数据库由调用方选择。
-- 仅补充缺失数据，重复执行不覆盖既有图形、颜色、排序、启停或默认配置。
-- 不更新 accounts；绑定已有账户请另行使用 2026-11-06-bind-account-icons.sql。
-- personal-bank-card 对应 manifest 的 bank-card，避免覆盖原有通用 bank-card 图标。
SET NAMES utf8mb4;
START TRANSACTION;

-- 中国银行长城电子借记卡
INSERT INTO icon_resources (resourceKey, name, svgContent, color)
SELECT 'account:boc-great-wall-debit', '中国银行长城电子借记卡', '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><g fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="8.5"/><path d="M12 3.5v6m0 5v6"/><rect x="8.5" y="9.5" width="7" height="5"/></g></svg>', '#B5283D'
WHERE NOT EXISTS (SELECT 1 FROM icon_resources WHERE resourceKey = 'account:boc-great-wall-debit');
INSERT INTO icon_scene_options (scene, iconKey, resourceId, label, groupKey, sortOrder, isDefault)
SELECT 'account', 'boc-great-wall-debit', r.id, '中国银行长城电子借记卡', 'card', 100, 0
FROM icon_resources r
WHERE r.resourceKey = 'account:boc-great-wall-debit'
  AND NOT EXISTS (SELECT 1 FROM icon_scene_options WHERE scene = 'account' AND iconKey = 'boc-great-wall-debit');
INSERT INTO account_icon_rules (optionId, accountType, accountSubType, isDefault)
SELECT o.id, 20, 0, 0 FROM icon_scene_options o
WHERE o.scene = 'account' AND o.iconKey = 'boc-great-wall-debit'
  AND NOT EXISTS (SELECT 1 FROM account_icon_rules WHERE optionId = o.id AND accountType = 20 AND accountSubType = 0);

-- 抖音月付
INSERT INTO icon_resources (resourceKey, name, svgContent, color)
SELECT 'account:douyin-monthly', '抖音月付', '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><path d="M14 3h3c.3 2.6 1.7 4.1 4 4.5v3c-1.6-.1-3-.7-4-1.5v7a5.5 5.5 0 1 1-5-5.5v3.2a2.4 2.4 0 1 0 2 2.3Z" fill="currentColor"/></svg>', '#242632'
WHERE NOT EXISTS (SELECT 1 FROM icon_resources WHERE resourceKey = 'account:douyin-monthly');
INSERT INTO icon_scene_options (scene, iconKey, resourceId, label, groupKey, sortOrder, isDefault)
SELECT 'account', 'douyin-monthly', r.id, '抖音月付', 'wallet', 101, 0
FROM icon_resources r
WHERE r.resourceKey = 'account:douyin-monthly'
  AND NOT EXISTS (SELECT 1 FROM icon_scene_options WHERE scene = 'account' AND iconKey = 'douyin-monthly');
INSERT INTO account_icon_rules (optionId, accountType, accountSubType, isDefault)
SELECT o.id, 30, 0, 0 FROM icon_scene_options o
WHERE o.scene = 'account' AND o.iconKey = 'douyin-monthly'
  AND NOT EXISTS (SELECT 1 FROM account_icon_rules WHERE optionId = o.id AND accountType = 30 AND accountSubType = 0);
INSERT INTO account_icon_rules (optionId, accountType, accountSubType, isDefault)
SELECT o.id, 10, 0, 0 FROM icon_scene_options o
WHERE o.scene = 'account' AND o.iconKey = 'douyin-monthly'
  AND NOT EXISTS (SELECT 1 FROM account_icon_rules WHERE optionId = o.id AND accountType = 10 AND accountSubType = 0);

-- 美团月付
INSERT INTO icon_resources (resourceKey, name, svgContent, color)
SELECT 'account:meituan-monthly', '美团月付', '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><g fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="4" y="6" width="16" height="15" rx="4"/><path d="M8 7V5a4 4 0 0 1 8 0v2m-8 6 4 4 4-4M12 11v6"/></g></svg>', '#C68B09'
WHERE NOT EXISTS (SELECT 1 FROM icon_resources WHERE resourceKey = 'account:meituan-monthly');
INSERT INTO icon_scene_options (scene, iconKey, resourceId, label, groupKey, sortOrder, isDefault)
SELECT 'account', 'meituan-monthly', r.id, '美团月付', 'wallet', 102, 0
FROM icon_resources r
WHERE r.resourceKey = 'account:meituan-monthly'
  AND NOT EXISTS (SELECT 1 FROM icon_scene_options WHERE scene = 'account' AND iconKey = 'meituan-monthly');
INSERT INTO account_icon_rules (optionId, accountType, accountSubType, isDefault)
SELECT o.id, 30, 0, 0 FROM icon_scene_options o
WHERE o.scene = 'account' AND o.iconKey = 'meituan-monthly'
  AND NOT EXISTS (SELECT 1 FROM account_icon_rules WHERE optionId = o.id AND accountType = 30 AND accountSubType = 0);
INSERT INTO account_icon_rules (optionId, accountType, accountSubType, isDefault)
SELECT o.id, 10, 0, 0 FROM icon_scene_options o
WHERE o.scene = 'account' AND o.iconKey = 'meituan-monthly'
  AND NOT EXISTS (SELECT 1 FROM account_icon_rules WHERE optionId = o.id AND accountType = 10 AND accountSubType = 0);

-- 京东白条
INSERT INTO icon_resources (resourceKey, name, svgContent, color)
SELECT 'account:jd-baitiao', '京东白条', '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><g fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M6 3h12v18l-3-2-3 2-3-2-3 2Z"/><path d="M9 7h6M9 11h6m-6 4h3"/></g></svg>', '#E83946'
WHERE NOT EXISTS (SELECT 1 FROM icon_resources WHERE resourceKey = 'account:jd-baitiao');
INSERT INTO icon_scene_options (scene, iconKey, resourceId, label, groupKey, sortOrder, isDefault)
SELECT 'account', 'jd-baitiao', r.id, '京东白条', 'wallet', 103, 0
FROM icon_resources r
WHERE r.resourceKey = 'account:jd-baitiao'
  AND NOT EXISTS (SELECT 1 FROM icon_scene_options WHERE scene = 'account' AND iconKey = 'jd-baitiao');
INSERT INTO account_icon_rules (optionId, accountType, accountSubType, isDefault)
SELECT o.id, 30, 0, 0 FROM icon_scene_options o
WHERE o.scene = 'account' AND o.iconKey = 'jd-baitiao'
  AND NOT EXISTS (SELECT 1 FROM account_icon_rules WHERE optionId = o.id AND accountType = 30 AND accountSubType = 0);
INSERT INTO account_icon_rules (optionId, accountType, accountSubType, isDefault)
SELECT o.id, 10, 0, 0 FROM icon_scene_options o
WHERE o.scene = 'account' AND o.iconKey = 'jd-baitiao'
  AND NOT EXISTS (SELECT 1 FROM account_icon_rules WHERE optionId = o.id AND accountType = 10 AND accountSubType = 0);

-- 工银亚洲湾区通借记卡
INSERT INTO icon_resources (resourceKey, name, svgContent, color)
SELECT 'account:icbc-asia-bay-debit', '工银亚洲湾区通借记卡', '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><g fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M3 15h18M4 15l3-8 5 5 5-5 3 8M7 7v12m10-12v12M3 19h18"/></g><circle cx="12" cy="5" r="2" fill="currentColor"/></svg>', '#C93442'
WHERE NOT EXISTS (SELECT 1 FROM icon_resources WHERE resourceKey = 'account:icbc-asia-bay-debit');
INSERT INTO icon_scene_options (scene, iconKey, resourceId, label, groupKey, sortOrder, isDefault)
SELECT 'account', 'icbc-asia-bay-debit', r.id, '工银亚洲湾区通借记卡', 'card', 104, 0
FROM icon_resources r
WHERE r.resourceKey = 'account:icbc-asia-bay-debit'
  AND NOT EXISTS (SELECT 1 FROM icon_scene_options WHERE scene = 'account' AND iconKey = 'icbc-asia-bay-debit');
INSERT INTO account_icon_rules (optionId, accountType, accountSubType, isDefault)
SELECT o.id, 20, 0, 0 FROM icon_scene_options o
WHERE o.scene = 'account' AND o.iconKey = 'icbc-asia-bay-debit'
  AND NOT EXISTS (SELECT 1 FROM account_icon_rules WHERE optionId = o.id AND accountType = 20 AND accountSubType = 0);

-- 数字人民币
INSERT INTO icon_resources (resourceKey, name, svgContent, color)
SELECT 'account:digital-rmb', '数字人民币', '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><g fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="4" y="2.5" width="16" height="19" rx="4"/><path d="m8 7 4 5 4-5m-8 5h8m-8 3h8m-4-3v6"/></g></svg>', '#DF5349'
WHERE NOT EXISTS (SELECT 1 FROM icon_resources WHERE resourceKey = 'account:digital-rmb');
INSERT INTO icon_scene_options (scene, iconKey, resourceId, label, groupKey, sortOrder, isDefault)
SELECT 'account', 'digital-rmb', r.id, '数字人民币', 'wallet', 105, 0
FROM icon_resources r
WHERE r.resourceKey = 'account:digital-rmb'
  AND NOT EXISTS (SELECT 1 FROM icon_scene_options WHERE scene = 'account' AND iconKey = 'digital-rmb');
INSERT INTO account_icon_rules (optionId, accountType, accountSubType, isDefault)
SELECT o.id, 30, 0, 0 FROM icon_scene_options o
WHERE o.scene = 'account' AND o.iconKey = 'digital-rmb'
  AND NOT EXISTS (SELECT 1 FROM account_icon_rules WHERE optionId = o.id AND accountType = 30 AND accountSubType = 0);

-- 农业银行借记卡
INSERT INTO icon_resources (resourceKey, name, svgContent, color)
SELECT 'account:abc-debit', '农业银行借记卡', '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><g fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="9"/><path d="M12 18V6m0 5L8 7m4 7L6.5 9m5.5 2 4-4m-4 7 5.5-5M8 18h8"/></g></svg>', '#008B78'
WHERE NOT EXISTS (SELECT 1 FROM icon_resources WHERE resourceKey = 'account:abc-debit');
INSERT INTO icon_scene_options (scene, iconKey, resourceId, label, groupKey, sortOrder, isDefault)
SELECT 'account', 'abc-debit', r.id, '农业银行借记卡', 'card', 106, 0
FROM icon_resources r
WHERE r.resourceKey = 'account:abc-debit'
  AND NOT EXISTS (SELECT 1 FROM icon_scene_options WHERE scene = 'account' AND iconKey = 'abc-debit');
INSERT INTO account_icon_rules (optionId, accountType, accountSubType, isDefault)
SELECT o.id, 20, 0, 0 FROM icon_scene_options o
WHERE o.scene = 'account' AND o.iconKey = 'abc-debit'
  AND NOT EXISTS (SELECT 1 FROM account_icon_rules WHERE optionId = o.id AND accountType = 20 AND accountSubType = 0);

-- 银行卡
INSERT INTO icon_resources (resourceKey, name, svgContent, color)
SELECT 'account:personal-bank-card', '银行卡', '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><g fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="2.5" y="4.5" width="19" height="15" rx="3"/><path d="M3 9h18M6 15h4m5 0h3"/></g></svg>', '#5878B5'
WHERE NOT EXISTS (SELECT 1 FROM icon_resources WHERE resourceKey = 'account:personal-bank-card');
INSERT INTO icon_scene_options (scene, iconKey, resourceId, label, groupKey, sortOrder, isDefault)
SELECT 'account', 'personal-bank-card', r.id, '银行卡', 'card', 108, 0
FROM icon_resources r
WHERE r.resourceKey = 'account:personal-bank-card'
  AND NOT EXISTS (SELECT 1 FROM icon_scene_options WHERE scene = 'account' AND iconKey = 'personal-bank-card');
INSERT INTO account_icon_rules (optionId, accountType, accountSubType, isDefault)
SELECT o.id, 20, 0, 0 FROM icon_scene_options o
WHERE o.scene = 'account' AND o.iconKey = 'personal-bank-card'
  AND NOT EXISTS (SELECT 1 FROM account_icon_rules WHERE optionId = o.id AND accountType = 20 AND accountSubType = 0);

-- 工商银行星座卡银联
INSERT INTO icon_resources (resourceKey, name, svgContent, color)
SELECT 'account:icbc-zodiac-unionpay', '工商银行星座卡银联', '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><g fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="2.5" y="4.5" width="19" height="15" rx="3"/><path d="M3 9h18M6 15h4"/></g><g transform="translate(11 10) scale(.43)"><g fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="9"/><path d="M8 7h8M8 17h8M10 7v10m4-10v10M3 10h4v4H3m18-4h-4v4h4"/></g></g><path d="m6 7 .7 1.5 1.7.2-1.2 1.1.3 1.7L6 10.7l-1.5.8.3-1.7-1.2-1.1 1.7-.2Z" fill="currentColor"/><path d="m4 17 2-3h2l-2 3Zm3 0 2-3h2l-2 3Z" fill="currentColor" opacity=".45"/></svg>', '#C93442'
WHERE NOT EXISTS (SELECT 1 FROM icon_resources WHERE resourceKey = 'account:icbc-zodiac-unionpay');
INSERT INTO icon_scene_options (scene, iconKey, resourceId, label, groupKey, sortOrder, isDefault)
SELECT 'account', 'icbc-zodiac-unionpay', r.id, '工商银行星座卡银联', 'card', 112, 0
FROM icon_resources r
WHERE r.resourceKey = 'account:icbc-zodiac-unionpay'
  AND NOT EXISTS (SELECT 1 FROM icon_scene_options WHERE scene = 'account' AND iconKey = 'icbc-zodiac-unionpay');
INSERT INTO account_icon_rules (optionId, accountType, accountSubType, isDefault)
SELECT o.id, 10, 0, 0 FROM icon_scene_options o
WHERE o.scene = 'account' AND o.iconKey = 'icbc-zodiac-unionpay'
  AND NOT EXISTS (SELECT 1 FROM account_icon_rules WHERE optionId = o.id AND accountType = 10 AND accountSubType = 0);

-- 工商银行星座卡 VISA
INSERT INTO icon_resources (resourceKey, name, svgContent, color)
SELECT 'account:icbc-zodiac-visa', '工商银行星座卡 VISA', '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><g fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="2.5" y="4.5" width="19" height="15" rx="3"/><path d="M3 9h18M6 15h4"/></g><g transform="translate(11 10) scale(.43)"><g fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="9"/><path d="M8 7h8M8 17h8M10 7v10m4-10v10M3 10h4v4H3m18-4h-4v4h4"/></g></g><path d="m6 7 .7 1.5 1.7.2-1.2 1.1.3 1.7L6 10.7l-1.5.8.3-1.7-1.2-1.1 1.7-.2Z" fill="currentColor"/><path d="m5 13 1.5 4 2-4" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/></svg>', '#9A497D'
WHERE NOT EXISTS (SELECT 1 FROM icon_resources WHERE resourceKey = 'account:icbc-zodiac-visa');
INSERT INTO icon_scene_options (scene, iconKey, resourceId, label, groupKey, sortOrder, isDefault)
SELECT 'account', 'icbc-zodiac-visa', r.id, '工商银行星座卡 VISA', 'card', 113, 0
FROM icon_resources r
WHERE r.resourceKey = 'account:icbc-zodiac-visa'
  AND NOT EXISTS (SELECT 1 FROM icon_scene_options WHERE scene = 'account' AND iconKey = 'icbc-zodiac-visa');
INSERT INTO account_icon_rules (optionId, accountType, accountSubType, isDefault)
SELECT o.id, 10, 0, 0 FROM icon_scene_options o
WHERE o.scene = 'account' AND o.iconKey = 'icbc-zodiac-visa'
  AND NOT EXISTS (SELECT 1 FROM account_icon_rules WHERE optionId = o.id AND accountType = 10 AND accountSubType = 0);

-- 工商银行 ETC
INSERT INTO icon_resources (resourceKey, name, svgContent, color)
SELECT 'account:icbc-etc', '工商银行 ETC', '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><g fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="m8 3-4 18M16 3l4 18M12 4v3m0 4v3m0 4v3M2.5 10h19"/><path d="M5 6h14"/></g></svg>', '#D76B38'
WHERE NOT EXISTS (SELECT 1 FROM icon_resources WHERE resourceKey = 'account:icbc-etc');
INSERT INTO icon_scene_options (scene, iconKey, resourceId, label, groupKey, sortOrder, isDefault)
SELECT 'account', 'icbc-etc', r.id, '工商银行 ETC', 'card', 114, 0
FROM icon_resources r
WHERE r.resourceKey = 'account:icbc-etc'
  AND NOT EXISTS (SELECT 1 FROM icon_scene_options WHERE scene = 'account' AND iconKey = 'icbc-etc');
INSERT INTO account_icon_rules (optionId, accountType, accountSubType, isDefault)
SELECT o.id, 10, 0, 0 FROM icon_scene_options o
WHERE o.scene = 'account' AND o.iconKey = 'icbc-etc'
  AND NOT EXISTS (SELECT 1 FROM account_icon_rules WHERE optionId = o.id AND accountType = 10 AND accountSubType = 0);

-- 农业银行无界信用卡
INSERT INTO icon_resources (resourceKey, name, svgContent, color)
SELECT 'account:abc-unbounded-credit', '农业银行无界信用卡', '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><g fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="2.5" y="4.5" width="19" height="15" rx="3"/><path d="M3 9h18M6 15h4"/></g><g transform="translate(11 10) scale(.43)"><g fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="9"/><path d="M12 18V6m0 5L8 7m4 7L6.5 9m5.5 2 4-4m-4 7 5.5-5M8 18h8"/></g></g><g fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M4 7c2-3 4 3 6 0"/></g></svg>', '#008B78'
WHERE NOT EXISTS (SELECT 1 FROM icon_resources WHERE resourceKey = 'account:abc-unbounded-credit');
INSERT INTO icon_scene_options (scene, iconKey, resourceId, label, groupKey, sortOrder, isDefault)
SELECT 'account', 'abc-unbounded-credit', r.id, '农业银行无界信用卡', 'card', 115, 0
FROM icon_resources r
WHERE r.resourceKey = 'account:abc-unbounded-credit'
  AND NOT EXISTS (SELECT 1 FROM icon_scene_options WHERE scene = 'account' AND iconKey = 'abc-unbounded-credit');
INSERT INTO account_icon_rules (optionId, accountType, accountSubType, isDefault)
SELECT o.id, 10, 0, 0 FROM icon_scene_options o
WHERE o.scene = 'account' AND o.iconKey = 'abc-unbounded-credit'
  AND NOT EXISTS (SELECT 1 FROM account_icon_rules WHERE optionId = o.id AND accountType = 10 AND accountSubType = 0);

-- 建设银行信用卡
INSERT INTO icon_resources (resourceKey, name, svgContent, color)
SELECT 'account:ccb-credit', '建设银行信用卡', '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><g fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M19 6a8.5 8.5 0 1 0 0 12l-3-3a4.3 4.3 0 1 1 0-6Z"/><path d="m14 9 4 3-4 3m4-3h3"/></g></svg>', '#2767B3'
WHERE NOT EXISTS (SELECT 1 FROM icon_resources WHERE resourceKey = 'account:ccb-credit');
INSERT INTO icon_scene_options (scene, iconKey, resourceId, label, groupKey, sortOrder, isDefault)
SELECT 'account', 'ccb-credit', r.id, '建设银行信用卡', 'card', 116, 0
FROM icon_resources r
WHERE r.resourceKey = 'account:ccb-credit'
  AND NOT EXISTS (SELECT 1 FROM icon_scene_options WHERE scene = 'account' AND iconKey = 'ccb-credit');
INSERT INTO account_icon_rules (optionId, accountType, accountSubType, isDefault)
SELECT o.id, 10, 0, 0 FROM icon_scene_options o
WHERE o.scene = 'account' AND o.iconKey = 'ccb-credit'
  AND NOT EXISTS (SELECT 1 FROM account_icon_rules WHERE optionId = o.id AND accountType = 10 AND accountSubType = 0);

-- 汇丰香港蓝狮子万事达卡
INSERT INTO icon_resources (resourceKey, name, svgContent, color)
SELECT 'account:hsbc-hk-blue-lion', '汇丰香港蓝狮子万事达卡', '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><path d="m2 5 7 7-7 7Zm20 0-7 7 7 7ZM4 4h16l-8 7Zm0 16h16l-8-7Z" fill="currentColor"/></svg>', '#286BA8'
WHERE NOT EXISTS (SELECT 1 FROM icon_resources WHERE resourceKey = 'account:hsbc-hk-blue-lion');
INSERT INTO icon_scene_options (scene, iconKey, resourceId, label, groupKey, sortOrder, isDefault)
SELECT 'account', 'hsbc-hk-blue-lion', r.id, '汇丰香港蓝狮子万事达卡', 'card', 117, 0
FROM icon_resources r
WHERE r.resourceKey = 'account:hsbc-hk-blue-lion'
  AND NOT EXISTS (SELECT 1 FROM icon_scene_options WHERE scene = 'account' AND iconKey = 'hsbc-hk-blue-lion');
INSERT INTO account_icon_rules (optionId, accountType, accountSubType, isDefault)
SELECT o.id, 10, 0, 0 FROM icon_scene_options o
WHERE o.scene = 'account' AND o.iconKey = 'hsbc-hk-blue-lion'
  AND NOT EXISTS (SELECT 1 FROM account_icon_rules WHERE optionId = o.id AND accountType = 10 AND accountSubType = 0);

-- 中信银行信用卡
INSERT INTO icon_resources (resourceKey, name, svgContent, color)
SELECT 'account:citic-credit', '中信银行信用卡', '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><path d="M5 3h5v5H5Zm9 0h5v5h-5ZM5 16h5v5H5Zm9 0h5v5h-5ZM2 10h7v4H2Zm13 0h7v4h-7Z" fill="currentColor"/></svg>', '#CF3B48'
WHERE NOT EXISTS (SELECT 1 FROM icon_resources WHERE resourceKey = 'account:citic-credit');
INSERT INTO icon_scene_options (scene, iconKey, resourceId, label, groupKey, sortOrder, isDefault)
SELECT 'account', 'citic-credit', r.id, '中信银行信用卡', 'card', 118, 0
FROM icon_resources r
WHERE r.resourceKey = 'account:citic-credit'
  AND NOT EXISTS (SELECT 1 FROM icon_scene_options WHERE scene = 'account' AND iconKey = 'citic-credit');
INSERT INTO account_icon_rules (optionId, accountType, accountSubType, isDefault)
SELECT o.id, 10, 0, 0 FROM icon_scene_options o
WHERE o.scene = 'account' AND o.iconKey = 'citic-credit'
  AND NOT EXISTS (SELECT 1 FROM account_icon_rules WHERE optionId = o.id AND accountType = 10 AND accountSubType = 0);

-- 平安银行信用卡
INSERT INTO icon_resources (resourceKey, name, svgContent, color)
SELECT 'account:pingan-credit', '平安银行信用卡', '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><g fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="m3 17 5-11 4 8 4-8 5 11M5 13h6m2 0h6M3 20h18"/></g></svg>', '#E77731'
WHERE NOT EXISTS (SELECT 1 FROM icon_resources WHERE resourceKey = 'account:pingan-credit');
INSERT INTO icon_scene_options (scene, iconKey, resourceId, label, groupKey, sortOrder, isDefault)
SELECT 'account', 'pingan-credit', r.id, '平安银行信用卡', 'card', 119, 0
FROM icon_resources r
WHERE r.resourceKey = 'account:pingan-credit'
  AND NOT EXISTS (SELECT 1 FROM icon_scene_options WHERE scene = 'account' AND iconKey = 'pingan-credit');
INSERT INTO account_icon_rules (optionId, accountType, accountSubType, isDefault)
SELECT o.id, 10, 0, 0 FROM icon_scene_options o
WHERE o.scene = 'account' AND o.iconKey = 'pingan-credit'
  AND NOT EXISTS (SELECT 1 FROM account_icon_rules WHERE optionId = o.id AND accountType = 10 AND accountSubType = 0);

-- ZABank VISA绿卡
INSERT INTO icon_resources (resourceKey, name, svgContent, color)
SELECT 'account:za-visa-green', 'ZABank VISA绿卡', '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><g fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M3 6h8l-8 12h8m3 0 4-12 4 12m-7-4h6"/></g></svg>', '#3AA94B'
WHERE NOT EXISTS (SELECT 1 FROM icon_resources WHERE resourceKey = 'account:za-visa-green');
INSERT INTO icon_scene_options (scene, iconKey, resourceId, label, groupKey, sortOrder, isDefault)
SELECT 'account', 'za-visa-green', r.id, 'ZABank VISA绿卡', 'card', 120, 0
FROM icon_resources r
WHERE r.resourceKey = 'account:za-visa-green'
  AND NOT EXISTS (SELECT 1 FROM icon_scene_options WHERE scene = 'account' AND iconKey = 'za-visa-green');
INSERT INTO account_icon_rules (optionId, accountType, accountSubType, isDefault)
SELECT o.id, 10, 0, 0 FROM icon_scene_options o
WHERE o.scene = 'account' AND o.iconKey = 'za-visa-green'
  AND NOT EXISTS (SELECT 1 FROM account_icon_rules WHERE optionId = o.id AND accountType = 10 AND accountSubType = 0);

-- 蚂蚁花呗
INSERT INTO icon_resources (resourceKey, name, svgContent, color)
SELECT 'account:huabei', '蚂蚁花呗', '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><g fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M12 8c-5-8-10-2-6 1l6 3m0-4c5-8 10-2 6 1l-6 3m0 0c-7-3-10 4-5 6 3 1 4-3 5-6Zm0 0c7-3 10 4 5 6-3 1-4-3-5-6ZM12 12v9"/></g></svg>', '#209FCD'
WHERE NOT EXISTS (SELECT 1 FROM icon_resources WHERE resourceKey = 'account:huabei');
INSERT INTO icon_scene_options (scene, iconKey, resourceId, label, groupKey, sortOrder, isDefault)
SELECT 'account', 'huabei', r.id, '蚂蚁花呗', 'wallet', 121, 0
FROM icon_resources r
WHERE r.resourceKey = 'account:huabei'
  AND NOT EXISTS (SELECT 1 FROM icon_scene_options WHERE scene = 'account' AND iconKey = 'huabei');
INSERT INTO account_icon_rules (optionId, accountType, accountSubType, isDefault)
SELECT o.id, 10, 0, 0 FROM icon_scene_options o
WHERE o.scene = 'account' AND o.iconKey = 'huabei'
  AND NOT EXISTS (SELECT 1 FROM account_icon_rules WHERE optionId = o.id AND accountType = 10 AND accountSubType = 0);

-- 招商银行信用卡
INSERT INTO icon_resources (resourceKey, name, svgContent, color)
SELECT 'account:cmb-credit', '招商银行信用卡', '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none"><g fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="9"/><path d="m7 17 3-10 2 6 2-6 3 10M6 17h12"/></g></svg>', '#C43149'
WHERE NOT EXISTS (SELECT 1 FROM icon_resources WHERE resourceKey = 'account:cmb-credit');
INSERT INTO icon_scene_options (scene, iconKey, resourceId, label, groupKey, sortOrder, isDefault)
SELECT 'account', 'cmb-credit', r.id, '招商银行信用卡', 'card', 122, 0
FROM icon_resources r
WHERE r.resourceKey = 'account:cmb-credit'
  AND NOT EXISTS (SELECT 1 FROM icon_scene_options WHERE scene = 'account' AND iconKey = 'cmb-credit');
INSERT INTO account_icon_rules (optionId, accountType, accountSubType, isDefault)
SELECT o.id, 10, 0, 0 FROM icon_scene_options o
WHERE o.scene = 'account' AND o.iconKey = 'cmb-credit'
  AND NOT EXISTS (SELECT 1 FROM account_icon_rules WHERE optionId = o.id AND accountType = 10 AND accountSubType = 0);

-- 专项账本分类图标，仅补充缺失的资源与场景选项，保留已有配置。
/* lucide-react
ISC License

Copyright (c) 2026 Lucide Icons and Contributors

Permission to use, copy, modify, and/or distribute this software for any
purpose with or without fee is hereby granted, provided that the above
copyright notice and this permission notice appear in all copies.

THE SOFTWARE IS PROVIDED "AS IS" AND THE AUTHOR DISCLAIMS ALL WARRANTIES
WITH REGARD TO THIS SOFTWARE INCLUDING ALL IMPLIED WARRANTIES OF
MERCHANTABILITY AND FITNESS. IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR
ANY SPECIAL, DIRECT, INDIRECT, OR CONSEQUENTIAL DAMAGES OR ANY DAMAGES
WHATSOEVER RESULTING FROM LOSS OF USE, DATA OR PROFITS, WHETHER IN AN
ACTION OF CONTRACT, NEGLIGENCE OR OTHER TORTIOUS ACTION, ARISING OUT OF
OR IN CONNECTION WITH THE USE OR PERFORMANCE OF THIS SOFTWARE.

---

The following Lucide icons are derived from the Feather project:

airplay, alert-circle, alert-octagon, alert-triangle, aperture, arrow-down-circle, arrow-down-left, arrow-down-right, arrow-down, arrow-left-circle, arrow-left, arrow-right-circle, arrow-right, arrow-up-circle, arrow-up-left, arrow-up-right, arrow-up, at-sign, calendar, cast, check, chevron-down, chevron-left, chevron-right, chevron-up, chevrons-down, chevrons-left, chevrons-right, chevrons-up, circle, clipboard, clock, code, columns, command, compass, corner-down-left, corner-down-right, corner-left-down, corner-left-up, corner-right-down, corner-right-up, corner-up-left, corner-up-right, crosshair, database, divide-circle, divide-square, dollar-sign, download, external-link, feather, frown, hash, headphones, help-circle, info, italic, key, layout, life-buoy, link-2, link, loader, lock, log-in, log-out, maximize, meh, minimize, minimize-2, minus-circle, minus-square, minus, monitor, moon, more-horizontal, more-vertical, move, music, navigation-2, navigation, octagon, pause-circle, percent, plus-circle, plus-square, plus, power, radio, rss, search, server, share, shopping-bag, sidebar, smartphone, smile, square, table-2, tablet, target, terminal, trash-2, trash, triangle, tv, type, upload, x-circle, x-octagon, x-square, x, zoom-in, zoom-out

The MIT License (MIT) (for the icons listed above)

Copyright (c) 2013-present Cole Bemis

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
*/
INSERT IGNORE INTO icon_resources (resourceKey, name, svgContent, color) VALUES
  ('category:drafting-compass', '设计', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m12.99 6.74 1.93 3.44"></path><path d="M19.136 12a10 10 0 0 1-14.271 0"></path><path d="m21 21-2.16-3.84"></path><path d="m3 21 8.02-14.26"></path><circle cx="12" cy="5" r="2"></circle></svg>', '#E38A36'),
  ('category:pencil-ruler', '绘图', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M13 7 8.7 2.7a2.41 2.41 0 0 0-3.4 0L2.7 5.3a2.41 2.41 0 0 0 0 3.4L7 13"></path><path d="m8 6 2-2"></path><path d="m18 16 2-2"></path><path d="m17 11 4.3 4.3c.94.94.94 2.46 0 3.4l-2.6 2.6c-.94.94-2.46.94-3.4 0L11 17"></path><path d="M21.174 6.812a1 1 0 0 0-3.986-3.987L3.842 16.174a2 2 0 0 0-.5.83l-1.321 4.352a.5.5 0 0 0 .623.622l4.353-1.32a2 2 0 0 0 .83-.497z"></path><path d="m15 5 4 4"></path></svg>', '#E38A36'),
  ('category:ruler', '测量', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M21.3 15.3a2.4 2.4 0 0 1 0 3.4l-2.6 2.6a2.4 2.4 0 0 1-3.4 0L2.7 8.7a2.41 2.41 0 0 1 0-3.4l2.6-2.6a2.41 2.41 0 0 1 3.4 0Z"></path><path d="m14.5 12.5 2-2"></path><path d="m11.5 9.5 2-2"></path><path d="m8.5 6.5 2-2"></path><path d="m17.5 15.5 2-2"></path></svg>', '#E38A36'),
  ('category:image', '图片', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect width="18" height="18" x="3" y="3" rx="2" ry="2"></rect><circle cx="9" cy="9" r="2"></circle><path d="m21 15-3.086-3.086a2 2 0 0 0-2.828 0L6 21"></path></svg>', '#E38A36'),
  ('category:clipboard-check', '检查', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect width="8" height="4" x="8" y="2" rx="1" ry="1"></rect><path d="M16 4h2a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2h2"></path><path d="m9 14 2 2 4-4"></path></svg>', '#E38A36'),
  ('category:hammer', '施工', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m15 12-9.373 9.373a1 1 0 0 1-3.001-3L12 9"></path><path d="m18 15 4-4"></path><path d="m21.5 11.5-1.914-1.914A2 2 0 0 1 19 8.172v-.344a2 2 0 0 0-.586-1.414l-1.657-1.657A6 6 0 0 0 12.516 3H9l1.243 1.243A6 6 0 0 1 12 8.485V10l2 2h1.172a2 2 0 0 1 1.414.586L18.5 14.5"></path></svg>', '#E38A36'),
  ('category:brick-wall', '砖墙', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect width="18" height="18" x="3" y="3" rx="2"></rect><path d="M12 9v6"></path><path d="M16 15v6"></path><path d="M16 3v6"></path><path d="M3 15h18"></path><path d="M3 9h18"></path><path d="M8 15v6"></path><path d="M8 3v6"></path></svg>', '#E38A36'),
  ('category:axe', '木工', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m14 12-8.381 8.38a1 1 0 0 1-3.001-3L11 9"></path><path d="M15 15.5a.5.5 0 0 0 .5.5A6.5 6.5 0 0 0 22 9.5a.5.5 0 0 0-.5-.5h-1.672a2 2 0 0 1-1.414-.586l-5.062-5.062a1.205 1.205 0 0 0-1.704 0L9.352 5.648a1.205 1.205 0 0 0 0 1.704l5.062 5.062A2 2 0 0 1 15 13.828z"></path></svg>', '#E38A36'),
  ('category:paint-roller', '刷漆', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect width="16" height="6" x="2" y="2" rx="2"></rect><path d="M10 16v-2a2 2 0 0 1 2-2h8a2 2 0 0 0 2-2V7a2 2 0 0 0-2-2h-2"></path><rect width="4" height="6" x="8" y="16" rx="1"></rect></svg>', '#E38A36'),
  ('category:construction', '建材', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="2" y="6" width="20" height="8" rx="1"></rect><path d="M17 14v7"></path><path d="M7 14v7"></path><path d="M17 3v3"></path><path d="M7 3v3"></path><path d="M10 14 2.3 6.3"></path><path d="m14 6 7.7 7.7"></path><path d="m8 6 8 8"></path></svg>', '#E38A36'),
  ('category:grid2x2', '瓷砖', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3v18"></path><path d="M3 12h18"></path><rect x="3" y="3" width="18" height="18" rx="2"></rect></svg>', '#E38A36'),
  ('category:panels-top-left', '地板', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect width="18" height="18" x="3" y="3" rx="2"></rect><path d="M3 9h18"></path><path d="M9 21V9"></path></svg>', '#E38A36'),
  ('category:layers', '板材', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12.83 2.18a2 2 0 0 0-1.66 0L2.6 6.08a1 1 0 0 0 0 1.83l8.58 3.91a2 2 0 0 0 1.66 0l8.58-3.9a1 1 0 0 0 0-1.83z"></path><path d="M2 12a1 1 0 0 0 .58.91l8.6 3.91a2 2 0 0 0 1.65 0l8.58-3.9A1 1 0 0 0 22 12"></path><path d="M2 17a1 1 0 0 0 .58.91l8.6 3.91a2 2 0 0 0 1.65 0l8.58-3.9A1 1 0 0 0 22 17"></path></svg>', '#E38A36'),
  ('category:paint-bucket', '涂料', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M11 7 6 2"></path><path d="M18.992 12H2.041"></path><path d="M21.145 18.38A3.34 3.34 0 0 1 20 16.5a3.3 3.3 0 0 1-1.145 1.88c-.575.46-.855 1.02-.855 1.595A2 2 0 0 0 20 22a2 2 0 0 0 2-2.025c0-.58-.285-1.13-.855-1.595"></path><path d="m8.5 4.5 2.148-2.148a1.205 1.205 0 0 1 1.704 0l7.296 7.296a1.205 1.205 0 0 1 0 1.704l-7.592 7.592a3.615 3.615 0 0 1-5.112 0l-3.888-3.888a3.615 3.615 0 0 1 0-5.112L5.67 7.33"></path></svg>', '#E38A36'),
  ('category:plug', '插头', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 22v-5"></path><path d="M15 8V2"></path><path d="M17 8a1 1 0 0 1 1 1v4a4 4 0 0 1-4 4h-4a4 4 0 0 1-4-4V9a1 1 0 0 1 1-1z"></path><path d="M9 8V2"></path></svg>', '#E38A36'),
  ('category:droplets', '水滴', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M7 16.3c2.2 0 4-1.83 4-4.05 0-1.16-.57-2.26-1.71-3.19S7.29 6.75 7 5.3c-.29 1.45-1.14 2.84-2.29 3.76S3 11.1 3 12.25c0 2.22 1.8 4.05 4 4.05z"></path><path d="M12.56 6.6A10.97 10.97 0 0 0 14 3.02c.5 2.5 2 4.9 4 6.5s3 3.5 3 5.5a6.98 6.98 0 0 1-11.91 4.97"></path></svg>', '#E38A36'),
  ('category:door-open', '室内门', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M11 20H2"></path><path d="M11 4.562v16.157a1 1 0 0 0 1.242.97L19 20V5.562a2 2 0 0 0-1.515-1.94l-4-1A2 2 0 0 0 11 4.561z"></path><path d="M11 4H8a2 2 0 0 0-2 2v14"></path><path d="M14 12h.01"></path><path d="M22 20h-3"></path></svg>', '#E38A36'),
  ('category:door-closed', '入户门', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M10 12h.01"></path><path d="M18 20V6a2 2 0 0 0-2-2H8a2 2 0 0 0-2 2v14"></path><path d="M2 20h20"></path></svg>', '#E38A36'),
  ('category:key-round', '钥匙', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M2.586 17.414A2 2 0 0 0 2 18.828V21a1 1 0 0 0 1 1h3a1 1 0 0 0 1-1v-1a1 1 0 0 1 1-1h1a1 1 0 0 0 1-1v-1a1 1 0 0 1 1-1h.172a2 2 0 0 0 1.414-.586l.814-.814a6.5 6.5 0 1 0-4-4z"></path><circle cx="16.5" cy="7.5" r=".5" fill="currentColor"></circle></svg>', '#E38A36'),
  ('category:cooking-pot', '厨具', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M2 12h20"></path><path d="M20 12v8a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2v-8"></path><path d="m4 8 16-4"></path><path d="m8.86 6.78-.45-1.81a2 2 0 0 1 1.45-2.43l1.94-.48a2 2 0 0 1 2.43 1.46l.45 1.8"></path></svg>', '#E38A36'),
  ('category:footprints', '足迹', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 16v-2.38C4 11.5 2.97 10.5 3 8c.03-2.72 1.49-6 4.5-6C9.37 2 10 3.8 10 5.5c0 3.11-2 5.66-2 8.68V16a2 2 0 1 1-4 0Z"></path><path d="M20 20v-2.38c0-2.12 1.03-3.12 1-5.62-.03-2.72-1.49-6-4.5-6C14.63 6 14 7.8 14 9.5c0 3.11 2 5.66 2 8.68V20a2 2 0 1 0 4 0Z"></path><path d="M16 17h4"></path><path d="M4 13h4"></path></svg>', '#E38A36'),
  ('category:bed-double', '床', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M2 20v-8a2 2 0 0 1 2-2h16a2 2 0 0 1 2 2v8"></path><path d="M4 10V6a2 2 0 0 1 2-2h12a2 2 0 0 1 2 2v4"></path><path d="M12 4v6"></path><path d="M2 18h20"></path></svg>', '#E38A36'),
  ('category:armchair', '座椅', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M19 9V6a2 2 0 0 0-2-2H7a2 2 0 0 0-2 2v3"></path><path d="M3 16a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2v-5a2 2 0 0 0-4 0v1.5a.5.5 0 0 1-.5.5h-9a.5.5 0 0 1-.5-.5V11a2 2 0 0 0-4 0z"></path><path d="M5 18v2"></path><path d="M19 18v2"></path></svg>', '#E38A36'),
  ('category:archive', '收纳', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect width="20" height="5" x="2" y="3" rx="1"></rect><path d="M4 8v11a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8"></path><path d="M10 12h4"></path></svg>', '#E38A36'),
  ('category:air-vent', '空调', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M18 17.5a2.5 2.5 0 1 1-4 2.03V12"></path><path d="M6 12H4a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h16a2 2 0 0 1 2 2v5a2 2 0 0 1-2 2h-2"></path><path d="M6 8h12"></path><path d="M6.6 15.572A2 2 0 1 0 10 17v-5"></path></svg>', '#E38A36'),
  ('category:refrigerator', '冰箱', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M5 6a4 4 0 0 1 4-4h6a4 4 0 0 1 4 4v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6Z"></path><path d="M5 10h14"></path><path d="M15 7v6"></path></svg>', '#E38A36'),
  ('category:washing-machine', '洗衣机', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 6h3"></path><path d="M17 6h.01"></path><rect width="18" height="20" x="3" y="2" rx="2"></rect><circle cx="12" cy="13" r="5"></circle><path d="M12 18a2.5 2.5 0 0 0 0-5 2.5 2.5 0 0 1 0-5"></path></svg>', '#E38A36'),
  ('category:tv', '电视', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m17 2-5 5-5-5"></path><rect width="20" height="15" x="2" y="7" rx="2"></rect></svg>', '#E38A36'),
  ('category:house-wifi', '智能家居', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M9.5 13.866a4 4 0 0 1 5 .01"></path><path d="M12 17h.01"></path><path d="M3 10a2 2 0 0 1 .709-1.528l7-6a2 2 0 0 1 2.582 0l7 6A2 2 0 0 1 21 10v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"></path><path d="M7 10.754a8 8 0 0 1 10 0"></path></svg>', '#E38A36'),
  ('category:bath', '卫浴', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M10 4 8 6"></path><path d="M17 19v2"></path><path d="M2 12h20"></path><path d="M7 19v2"></path><path d="M9 5 7.621 3.621A2.121 2.121 0 0 0 4 5v12a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-5"></path></svg>', '#E38A36'),
  ('category:toilet', '马桶', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M7 12h13a1 1 0 0 1 1 1 5 5 0 0 1-5 5h-.598a.5.5 0 0 0-.424.765l1.544 2.47a.5.5 0 0 1-.424.765H5.402a.5.5 0 0 1-.424-.765L7 18"></path><path d="M8 18a5 5 0 0 1-5-5V4a2 2 0 0 1 2-2h8a2 2 0 0 1 2 2v8"></path></svg>', '#E38A36'),
  ('category:shower-head', '花洒', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m4 4 2.5 2.5"></path><path d="M13.5 6.5a4.95 4.95 0 0 0-7 7"></path><path d="M15 5 5 15"></path><path d="M14 17v.01"></path><path d="M10 16v.01"></path><path d="M13 13v.01"></path><path d="M16 10v.01"></path><path d="M11 20v.01"></path><path d="M17 14v.01"></path><path d="M20 11v.01"></path></svg>', '#E38A36'),
  ('category:lamp', '灯具', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 12v6"></path><path d="M4.077 10.615A1 1 0 0 0 5 12h14a1 1 0 0 0 .923-1.385l-3.077-7.384A2 2 0 0 0 15 2H9a2 2 0 0 0-1.846 1.23Z"></path><path d="M8 20a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v1a1 1 0 0 1-1 1H9a1 1 0 0 1-1-1z"></path></svg>', '#E38A36'),
  ('category:blinds', '窗帘', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 3h18"></path><path d="M20 7H8"></path><path d="M20 11H8"></path><path d="M10 19h10"></path><path d="M8 15h12"></path><path d="M4 3v14"></path><circle cx="4" cy="19" r="2"></circle></svg>', '#E38A36'),
  ('category:sprout', '绿植', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M14 9.536V7a4 4 0 0 1 4-4h1.5a.5.5 0 0 1 .5.5V5a4 4 0 0 1-4 4 4 4 0 0 0-4 4c0 2 1 3 1 5a5 5 0 0 1-1 3"></path><path d="M4 9a5 5 0 0 1 8 4 5 5 0 0 1-8-4"></path><path d="M5 21h14"></path></svg>', '#E38A36'),
  ('category:recycle', '回收', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M7 19H4.815a1.83 1.83 0 0 1-1.57-.881 1.785 1.785 0 0 1-.004-1.784L7.196 9.5"></path><path d="M11 19h8.203a1.83 1.83 0 0 0 1.556-.89 1.784 1.784 0 0 0 0-1.775l-1.226-2.12"></path><path d="m14 16-3 3 3 3"></path><path d="M8.293 13.596 7.196 9.5 3.1 10.598"></path><path d="m9.344 5.811 1.093-1.892A1.83 1.83 0 0 1 11.985 3a1.784 1.784 0 0 1 1.546.888l3.943 6.843"></path><path d="m13.378 9.633 4.096 1.098 1.097-4.096"></path></svg>', '#269D87'),
  ('category:id-card', '证件', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M16 10h2"></path><path d="M16 14h2"></path><path d="M6.17 15a3 3 0 0 1 5.66 0"></path><circle cx="9" cy="11" r="2"></circle><rect x="2" y="5" width="20" height="14" rx="2"></rect></svg>', '#347DF0'),
  ('category:battery-charging', '换电', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m11 7-3 5h4l-3 5"></path><path d="M14.856 6H16a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2h-2.935"></path><path d="M22 14v-4"></path><path d="M5.14 18H4a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h2.936"></path></svg>', '#347DF0'),
  ('category:warehouse', '仓库', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M18 21V10a1 1 0 0 0-1-1H7a1 1 0 0 0-1 1v11"></path><path d="M22 19a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V8a2 2 0 0 1 1.132-1.803l7.95-3.974a2 2 0 0 1 1.837 0l7.948 3.974A2 2 0 0 1 22 8z"></path><path d="M6 13h12"></path><path d="M6 17h12"></path></svg>', '#347DF0'),
  ('category:tickets', '票据', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m3.173 8.18 11-5a2 2 0 0 1 2.647.993L18.56 8"></path><path d="M6 10V8"></path><path d="M6 14v1"></path><path d="M6 19v2"></path><rect x="2" y="8" width="20" height="13" rx="2"></rect></svg>', '#347DF0'),
  ('category:settings', '保养', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M9.671 4.136a2.34 2.34 0 0 1 4.659 0 2.34 2.34 0 0 0 3.319 1.915 2.34 2.34 0 0 1 2.33 4.033 2.34 2.34 0 0 0 0 3.831 2.34 2.34 0 0 1-2.33 4.033 2.34 2.34 0 0 0-3.319 1.915 2.34 2.34 0 0 1-4.659 0 2.34 2.34 0 0 0-3.32-1.915 2.34 2.34 0 0 1-2.33-4.033 2.34 2.34 0 0 0 0-3.831A2.34 2.34 0 0 1 6.35 6.051a2.34 2.34 0 0 0 3.319-1.915"></path><circle cx="12" cy="12" r="3"></circle></svg>', '#347DF0'),
  ('category:droplet', '液体', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 22a7 7 0 0 0 7-7c0-2-1-3.9-3-5.5s-3.5-4-4-6.5c-.5 2.5-2 4.9-4 6.5C6 11.1 5 13 5 15a7 7 0 0 0 7 7z"></path></svg>', '#347DF0'),
  ('category:funnel', '过滤', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M10 20a1 1 0 0 0 .553.895l2 1A1 1 0 0 0 14 21v-7a2 2 0 0 1 .517-1.341L21.74 4.67A1 1 0 0 0 21 3H3a1 1 0 0 0-.742 1.67l7.225 7.989A2 2 0 0 1 10 14z"></path></svg>', '#347DF0'),
  ('category:disc', '轮胎', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="10"></circle><circle cx="12" cy="12" r="2"></circle></svg>', '#347DF0'),
  ('category:battery', '电瓶', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M 22 14 L 22 10"></path><rect x="2" y="6" width="16" height="12" rx="2"></rect></svg>', '#347DF0'),
  ('category:triangle-alert', '事故', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m21.73 18-8-14a2 2 0 0 0-3.48 0l-8 14A2 2 0 0 0 4 21h16a2 2 0 0 0 1.73-3"></path><path d="M12 9v4"></path><path d="M12 17h.01"></path></svg>', '#347DF0'),
  ('category:cog', '零件', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M11 10.27 7 3.34"></path><path d="m11 13.73-4 6.93"></path><path d="M12 22v-2"></path><path d="M12 2v2"></path><path d="M14 12h8"></path><path d="m17 20.66-1-1.73"></path><path d="m17 3.34-1 1.73"></path><path d="M2 12h2"></path><path d="m20.66 17-1.73-1"></path><path d="m20.66 7-1.73 1"></path><path d="m3.34 17 1.73-1"></path><path d="m3.34 7 1.73 1"></path><circle cx="12" cy="12" r="2"></circle><circle cx="12" cy="12" r="8"></circle></svg>', '#347DF0'),
  ('category:shield-check', '保障', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M20 13c0 5-3.5 7.5-7.66 8.95a1 1 0 0 1-.67-.01C7.5 20.5 4 18 4 13V6a1 1 0 0 1 1-1c2 0 4.5-1.2 6.24-2.72a1.17 1.17 0 0 1 1.52 0C14.51 3.81 17 5 19 5a1 1 0 0 1 1 1z"></path><path d="m9 12 2 2 4-4"></path></svg>', '#347DF0'),
  ('category:sparkles', '美容', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M11.017 2.814a1 1 0 0 1 1.966 0l1.051 5.558a2 2 0 0 0 1.594 1.594l5.558 1.051a1 1 0 0 1 0 1.966l-5.558 1.051a2 2 0 0 0-1.594 1.594l-1.051 5.558a1 1 0 0 1-1.966 0l-1.051-5.558a2 2 0 0 0-1.594-1.594l-5.558-1.051a1 1 0 0 1 0-1.966l5.558-1.051a2 2 0 0 0 1.594-1.594z"></path><path d="M20 2v4"></path><path d="M22 4h-4"></path><circle cx="4" cy="20" r="2"></circle></svg>', '#347DF0'),
  ('category:baby', '婴幼儿', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M10 16c.5.3 1.2.5 2 .5s1.5-.2 2-.5"></path><path d="M15 12h.01"></path><path d="M19.38 6.813A9 9 0 0 1 20.8 10.2a2 2 0 0 1 0 3.6 9 9 0 0 1-17.6 0 2 2 0 0 1 0-3.6A9 9 0 0 1 12 3c2 0 3.5 1.1 3.5 2.5s-.9 2.5-2 2.5c-.8 0-1.5-.4-1.5-1"></path><path d="M9 12h.01"></path></svg>', '#805AD5'),
  ('category:backpack', '书包', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 10a4 4 0 0 1 4-4h8a4 4 0 0 1 4 4v10a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2z"></path><path d="M8 10h8"></path><path d="M8 18h8"></path><path d="M8 22v-6a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v6"></path><path d="M9 6V4a2 2 0 0 1 2-2h2a2 2 0 0 1 2 2v2"></path></svg>', '#805AD5'),
  ('category:school', '学校', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M14 21v-3a2 2 0 0 0-4 0v3"></path><path d="M18 4.933V21"></path><path d="m4 6 7.106-3.79a2 2 0 0 1 1.788 0L20 6"></path><path d="m6 11-3.52 2.147a1 1 0 0 0-.48.854V19a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2v-5a1 1 0 0 0-.48-.853L18 11"></path><path d="M6 4.933V21"></path><circle cx="12" cy="9" r="2"></circle></svg>', '#805AD5'),
  ('category:blocks', '积木', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M10 22V7a1 1 0 0 0-1-1H4a2 2 0 0 0-2 2v12a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-5a1 1 0 0 0-1-1H2"></path><rect x="14" y="2" width="8" height="8" rx="1"></rect></svg>', '#805AD5'),
  ('category:moon', '夜间', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M20.985 12.486a9 9 0 1 1-9.473-9.472c.405-.022.617.46.402.803a6 6 0 0 0 8.268 8.268c.344-.215.825-.004.803.401"></path></svg>', '#805AD5'),
  ('category:calendar-days', '日历', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M8 2v3"></path><path d="M16 2v3"></path><rect x="3" y="3" width="18" height="18" rx="2"></rect><path d="M3 9h18"></path><path d="M8 13h.01"></path><path d="M12 13h.01"></path><path d="M16 13h.01"></path><path d="M8 17h.01"></path><path d="M12 17h.01"></path><path d="M16 17h.01"></path></svg>', '#805AD5'),
  ('category:languages', '外语', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m5 8 6 6"></path><path d="m4 14 6-6 2-3"></path><path d="M2 5h12"></path><path d="M7 2h1"></path><path d="m22 22-5-10-5 10"></path><path d="M14 18h6"></path></svg>', '#805AD5'),
  ('category:code', '编程', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m16 18 6-6-6-6"></path><path d="m8 6-6 6 6 6"></path></svg>', '#805AD5'),
  ('category:palette', '美术', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 22a1 1 0 0 1 0-20 10 9 0 0 1 10 9 5 5 0 0 1-5 5h-2.25a1.75 1.75 0 0 0-1.4 2.8l.3.4a1.75 1.75 0 0 1-1.4 2.8z"></path><circle cx="13.5" cy="6.5" r=".5" fill="currentColor"></circle><circle cx="17.5" cy="10.5" r=".5" fill="currentColor"></circle><circle cx="6.5" cy="12.5" r=".5" fill="currentColor"></circle><circle cx="8.5" cy="7.5" r=".5" fill="currentColor"></circle></svg>', '#805AD5'),
  ('category:chess-knight', '棋类', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M5 20a2 2 0 0 1 2-2h10a2 2 0 0 1 2 2v1a1 1 0 0 1-1 1H6a1 1 0 0 1-1-1z"></path><path d="M16.5 18c1-2 2.5-5 2.5-9a7 7 0 0 0-7-7H6.635a1 1 0 0 0-.768 1.64L7 5l-2.32 5.802a2 2 0 0 0 .95 2.526l2.87 1.456"></path><path d="m15 5 1.425-1.425"></path><path d="m17 8 1.53-1.53"></path><path d="M9.713 12.185 7 18"></path></svg>', '#805AD5'),
  ('category:book-open', '阅读', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 5v16"></path><path d="M20.001 19A2 2 0 0022 17V5a2 2 0 00-1.999-2L16 3.002A5 5 0 0012 5a5 5 0 00-4-2H4a2 2 0 00-2 2v12a2 2 0 001.999 2H8a5 5 0 014 2 5 5 0 014-2z"></path></svg>', '#805AD5'),
  ('category:pencil', '文具', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M21.174 6.812a1 1 0 0 0-3.986-3.987L3.842 16.174a2 2 0 0 0-.5.83l-1.321 4.352a.5.5 0 0 0 .623.622l4.353-1.32a2 2 0 0 0 .83-.497z"></path><path d="m15 5 4 4"></path></svg>', '#805AD5'),
  ('category:tent', '露营', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3.5 21 14 3"></path><path d="M20.5 21 10 3"></path><path d="M15.5 21 12 15l-3.5 6"></path><path d="M2 21h20"></path></svg>', '#805AD5'),
  ('category:snowflake', '冰雪', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m10 20-1.25-2.5L6 18"></path><path d="M10 4 8.75 6.5 6 6"></path><path d="m14 20 1.25-2.5L18 18"></path><path d="m14 4 1.25 2.5L18 6"></path><path d="m17 21-3-6h-4"></path><path d="m17 3-3 6 1.5 3"></path><path d="M2 12h6.5L10 9"></path><path d="m20 10-1.5 2 1.5 2"></path><path d="M22 12h-6.5L14 15"></path><path d="m4 10 1.5 2L4 14"></path><path d="m7 21 3-6-1.5-3"></path><path d="m7 3 3 6h4"></path></svg>', '#805AD5'),
  ('category:award', '奖章', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m15.477 12.89 1.515 8.526a.5.5 0 0 1-.81.47l-3.58-2.687a1 1 0 0 0-1.197 0l-3.586 2.686a.5.5 0 0 1-.81-.469l1.514-8.526"></path><circle cx="12" cy="8" r="6"></circle></svg>', '#805AD5'),
  ('category:trophy', '奖杯', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M10 14.66V17a1 1 0 0 1-1 1 2 2 0 0 0-2 2v2"></path><path d="M14 14.66V17a1 1 0 0 0 1 1 2 2 0 0 1 2 2v2"></path><path d="M17.916 10H19.5A2.5 2.5 0 0 0 22 7.5V5a1 1 0 0 0-1-1h-3"></path><path d="M4 22h16"></path><path d="M6 9a6 6 0 0 0 12 0V3a1 1 0 0 0-1-1H7a1 1 0 0 0-1 1z"></path><path d="M6.084 10H4.5A2.5 2.5 0 0 1 2 7.5V5a1 1 0 0 1 1-1h3"></path></svg>', '#805AD5'),
  ('category:boxes', '库存', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M2.97 12.92A2 2 0 0 0 2 14.63v3.24a2 2 0 0 0 .97 1.71l3 1.8a2 2 0 0 0 2.06 0L12 19v-5.5l-5-3-4.03 2.42Z"></path><path d="m7 16.5-4.74-2.85"></path><path d="m7 16.5 5-3"></path><path d="M7 16.5v5.17"></path><path d="M12 13.5V19l3.97 2.38a2 2 0 0 0 2.06 0l3-1.8a2 2 0 0 0 .97-1.71v-3.24a2 2 0 0 0-.97-1.71L17 10.5l-5 3Z"></path><path d="m17 16.5-5-3"></path><path d="m17 16.5 4.74-2.85"></path><path d="M17 16.5v5.17"></path><path d="M7.97 4.42A2 2 0 0 0 7 6.13v4.37l5 3 5-3V6.13a2 2 0 0 0-.97-1.71l-3-1.8a2 2 0 0 0-2.06 0l-3 1.8Z"></path><path d="M12 8 7.26 5.15"></path><path d="m12 8 4.74-2.85"></path><path d="M12 13.5V8"></path></svg>', '#E46382'),
  ('category:package', '包装', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M11 21.73a2 2 0 0 0 2 0l7-4A2 2 0 0 0 21 16V8a2 2 0 0 0-1-1.73l-7-4a2 2 0 0 0-2 0l-7 4A2 2 0 0 0 3 8v8a2 2 0 0 0 1 1.73z"></path><path d="M12 22V12"></path><polyline points="3.29 7 12 12 20.71 7"></polyline><path d="m7.5 4.27 9 5.15"></path></svg>', '#E46382'),
  ('category:zap', '电费', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M15.914 4a1.5 1.5 0 00-2.474-1.561l-9 9A1.5 1.5 0 005.5 14h4.002a.5.5 0 01.471.666L8.086 20a1.5 1.5 0 002.475 1.56l9-9A1.5 1.5 0 0018.5 10h-3.997a.5.5 0 01-.472-.667z"></path></svg>', '#E46382'),
  ('category:percent', '提成', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><line x1="19" x2="5" y1="5" y2="19"></line><circle cx="6.5" cy="6.5" r="2.5"></circle><circle cx="17.5" cy="17.5" r="2.5"></circle></svg>', '#E46382'),
  ('category:truck', '货运', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M14 18V6a2 2 0 0 0-2-2H4a2 2 0 0 0-2 2v11a1 1 0 0 0 1 1h2"></path><path d="M15 18H9"></path><path d="M19 18h2a1 1 0 0 0 1-1v-3.65a1 1 0 0 0-.22-.624l-3.48-4.35A1 1 0 0 0 17.52 8H14"></path><circle cx="17" cy="18" r="2"></circle><circle cx="7" cy="18" r="2"></circle></svg>', '#E46382'),
  ('category:bike', '配送', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="18.5" cy="17.5" r="3.5"></circle><circle cx="5.5" cy="17.5" r="3.5"></circle><circle cx="15" cy="5" r="1"></circle><path d="M12 17.5V14l-3-3 4-3 2 3h2"></path></svg>', '#E46382'),
  ('category:megaphone', '广告', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M11 6a13 13 0 0 0 8.4-2.8A1 1 0 0 1 21 4v12a1 1 0 0 1-1.6.8A13 13 0 0 0 11 14H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2z"></path><path d="M6 14a12 12 0 0 0 2.4 7.2 2 2 0 0 0 3.2-2.4A8 8 0 0 1 10 14"></path><path d="M8 6v8"></path></svg>', '#E46382'),
  ('category:trending-up', '推广', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M16 7h6v6"></path><path d="m22 7-8.5 8.5-5-5L2 17"></path></svg>', '#E46382'),
  ('category:tags', '促销', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M13.172 2a2 2 0 0 1 1.414.586l6.71 6.71a2.4 2.4 0 0 1 0 3.408l-4.592 4.592a2.4 2.4 0 0 1-3.408 0l-6.71-6.71A2 2 0 0 1 6 9.172V3a1 1 0 0 1 1-1z"></path><path d="M2 7v6.172a2 2 0 0 0 .586 1.414l6.71 6.71a2.4 2.4 0 0 0 3.191.193"></path><circle cx="10.5" cy="6.5" r=".5" fill="currentColor"></circle></svg>', '#E46382'),
  ('category:newspaper', '报刊', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M15 18h-5"></path><path d="M18 14h-8"></path><path d="M4 22h16a2 2 0 0 0 2-2V4a2 2 0 0 0-2-2H8a2 2 0 0 0-2 2v16a2 2 0 0 1-4 0v-9a2 2 0 0 1 2-2h2"></path><rect width="8" height="4" x="10" y="6" rx="1"></rect></svg>', '#E46382'),
  ('category:monitor', '电脑', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect width="20" height="14" x="2" y="3" rx="2"></rect><line x1="8" x2="16" y1="21" y2="21"></line><line x1="12" x2="12" y1="17" y2="21"></line></svg>', '#E46382'),
  ('category:calculator', '会计', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect width="16" height="20" x="4" y="2" rx="2"></rect><line x1="8" x2="16" y1="6" y2="6"></line><line x1="16" x2="16" y1="14" y2="18"></line><path d="M16 10h.01"></path><path d="M12 10h.01"></path><path d="M8 10h.01"></path><path d="M12 14h.01"></path><path d="M8 14h.01"></path><path d="M12 18h.01"></path><path d="M8 18h.01"></path></svg>', '#E46382'),
  ('category:store', '店铺', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M15 21v-5a1 1 0 0 0-1-1h-4a1 1 0 0 0-1 1v5"></path><path d="M17.774 10.31a1.12 1.12 0 0 0-1.549 0 2.5 2.5 0 0 1-3.451 0 1.12 1.12 0 0 0-1.548 0 2.5 2.5 0 0 1-3.452 0 1.12 1.12 0 0 0-1.549 0 2.5 2.5 0 0 1-3.77-3.248l2.889-4.184A2 2 0 0 1 7 2h10a2 2 0 0 1 1.653.873l2.895 4.192a2.5 2.5 0 0 1-3.774 3.244"></path><path d="M4 10.95V19a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-8.05"></path></svg>', '#E46382'),
  ('category:brush', '清洁', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m11 10 3 3"></path><path d="M6.5 21A3.5 3.5 0 1 0 3 17.5a2.62 2.62 0 0 1-.708 1.792A1 1 0 0 0 3 21z"></path><path d="M9.969 17.031 21.378 5.624a1 1 0 0 0-3.002-3.002L6.967 14.031"></path></svg>', '#E46382'),
  ('category:soup', '食盆', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 21a9 9 0 0 0 9-9H3a9 9 0 0 0 9 9Z"></path><path d="M7 21h10"></path><path d="M19.5 12 22 6"></path><path d="M16.25 3c.27.1.8.53.75 1.36-.06.83-.93 1.2-1 2.02-.05.78.34 1.24.73 1.62"></path><path d="M11.25 3c.27.1.8.53.74 1.36-.05.83-.93 1.2-.98 2.02-.06.78.33 1.24.72 1.62"></path><path d="M6.25 3c.27.1.8.53.75 1.36-.06.83-.93 1.2-1 2.02-.05.78.34 1.24.74 1.62"></path></svg>', '#269D87'),
  ('category:cylinder', '罐头', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><ellipse cx="12" cy="5" rx="9" ry="3"></ellipse><path d="M3 5v14a9 3 0 0 0 18 0V5"></path></svg>', '#269D87'),
  ('category:bone', '骨头', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M17 10c.7-.7 1.69 0 2.5 0a2.5 2.5 0 1 0 0-5 .5.5 0 0 1-.5-.5 2.5 2.5 0 1 0-5 0c0 .81.7 1.8 0 2.5l-7 7c-.7.7-1.69 0-2.5 0a2.5 2.5 0 0 0 0 5c.28 0 .5.22.5.5a2.5 2.5 0 1 0 5 0c0-.81-.7-1.8 0-2.5Z"></path></svg>', '#269D87'),
  ('category:volleyball', '球类', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M11 7a16 16 20 0 1 10.98 4.362"></path><path d="M12 12a13 13 0 0 1-8.66 5"></path><path d="M16.83 13.634a16 16 0 0 1-9.267 7.328"></path><path d="M20.66 17A13 13 0 0 0 12 12a13 13 0 0 1 0-10"></path><path d="M8.17 15.366a16 16 0 0 1-1.713-11.69"></path><circle cx="12" cy="12" r="10"></circle></svg>', '#269D87'),
  ('category:utensils', '餐具', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 2v7c0 1.1.9 2 2 2h4a2 2 0 0 0 2-2V2"></path><path d="M7 2v20"></path><path d="M21 15V2a5 5 0 0 0-5 5v6c0 1.1.9 2 2 2h3Zm0 0v7"></path></svg>', '#269D87'),
  ('category:link', '牵引', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M10 13a5 5 0 0 0 7.54.54l3-3a5 5 0 0 0-7.07-7.07l-1.72 1.71"></path><path d="M14 11a5 5 0 0 0-7.54-.54l-3 3a5 5 0 0 0 7.07 7.07l1.71-1.71"></path></svg>', '#269D87'),
  ('category:syringe', '疫苗', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m18 2 4 4"></path><path d="m17 7 3-3"></path><path d="M19 9 8.7 19.3c-1 1-2.5 1-3.4 0l-.6-.6c-1-1-1-2.5 0-3.4L15 5"></path><path d="m9 11 4 4"></path><path d="m5 19-3 3"></path><path d="m14 4 6 6"></path></svg>', '#E05252'),
  ('category:bug-off', '驱虫', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 20v-8"></path><path d="M12.656 7H14a4 4 0 0 1 4 4v1.344"></path><path d="M14.12 3.88 16 2"></path><path d="M17.123 17.123A6 6 0 0 1 6 14v-3a4 4 0 0 1 1.72-3.287"></path><path d="m2 2 20 20"></path><path d="M21 5a4 4 0 0 1-3.55 3.97"></path><path d="M22 13h-3.344"></path><path d="M3 21a4 4 0 0 1 3.81-4"></path><path d="M3 5a4 4 0 0 0 3.55 3.97"></path><path d="M6 13H2"></path><path d="m8 2 1.88 1.88"></path><path d="M9.712 4.06A3 3 0 0 1 15 6v1.13"></path></svg>', '#E05252'),
  ('category:stethoscope', '体检', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M11 2v2"></path><path d="M5 2v2"></path><path d="M5 3H4a2 2 0 0 0-2 2v4a6 6 0 0 0 12 0V5a2 2 0 0 0-2-2h-1"></path><path d="M8 15a6 6 0 0 0 12 0v-3"></path><circle cx="20" cy="10" r="2"></circle></svg>', '#E05252'),
  ('category:scissors', '修剪', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="6" cy="6" r="3"></circle><path d="M8.12 8.12 12 12"></path><path d="M20 4 8.12 15.88"></path><circle cx="6" cy="18" r="3"></circle><path d="M14.8 14.8 20 20"></path></svg>', '#E05252'),
  ('category:soap-dispenser-droplet', '洗护', '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M10.5 2v4"></path><path d="M14 2H7a2 2 0 0 0-2 2"></path><path d="M19.29 14.76A6.67 6.67 0 0 1 17 11a6.6 6.6 0 0 1-2.29 3.76c-1.15.92-1.71 2.04-1.71 3.19 0 2.22 1.8 4.05 4 4.05s4-1.83 4-4.05c0-1.16-.57-2.26-1.71-3.19"></path><path d="M9.607 21H6a2 2 0 0 1-2-2v-7a2 2 0 0 1 2-2h7V7a1 1 0 0 0-1-1H9a1 1 0 0 0-1 1v3"></path></svg>', '#E05252');

INSERT IGNORE INTO icon_scene_options (scene, iconKey, resourceId, label, groupKey, sortOrder)
SELECT 'category', s.iconKey, r.id, r.name, s.groupKey, s.sortOrder
FROM (
  SELECT 'drafting-compass' AS iconKey, 'housing' AS groupKey, 1001 AS sortOrder
  UNION ALL SELECT 'pencil-ruler', 'housing', 1002
  UNION ALL SELECT 'ruler', 'housing', 1003
  UNION ALL SELECT 'image', 'housing', 1004
  UNION ALL SELECT 'clipboard-check', 'housing', 1005
  UNION ALL SELECT 'hammer', 'housing', 1006
  UNION ALL SELECT 'brick-wall', 'housing', 1007
  UNION ALL SELECT 'axe', 'housing', 1008
  UNION ALL SELECT 'paint-roller', 'housing', 1009
  UNION ALL SELECT 'construction', 'housing', 1010
  UNION ALL SELECT 'grid2x2', 'housing', 1011
  UNION ALL SELECT 'panels-top-left', 'housing', 1012
  UNION ALL SELECT 'layers', 'housing', 1013
  UNION ALL SELECT 'paint-bucket', 'housing', 1014
  UNION ALL SELECT 'plug', 'housing', 1015
  UNION ALL SELECT 'droplets', 'housing', 1016
  UNION ALL SELECT 'door-open', 'housing', 1017
  UNION ALL SELECT 'door-closed', 'housing', 1018
  UNION ALL SELECT 'key-round', 'housing', 1019
  UNION ALL SELECT 'cooking-pot', 'housing', 1020
  UNION ALL SELECT 'footprints', 'housing', 1021
  UNION ALL SELECT 'bed-double', 'housing', 1022
  UNION ALL SELECT 'armchair', 'housing', 1023
  UNION ALL SELECT 'archive', 'housing', 1024
  UNION ALL SELECT 'air-vent', 'housing', 1025
  UNION ALL SELECT 'refrigerator', 'housing', 1026
  UNION ALL SELECT 'washing-machine', 'housing', 1027
  UNION ALL SELECT 'tv', 'housing', 1028
  UNION ALL SELECT 'house-wifi', 'housing', 1029
  UNION ALL SELECT 'bath', 'housing', 1030
  UNION ALL SELECT 'toilet', 'housing', 1031
  UNION ALL SELECT 'shower-head', 'housing', 1032
  UNION ALL SELECT 'lamp', 'housing', 1033
  UNION ALL SELECT 'blinds', 'housing', 1034
  UNION ALL SELECT 'sprout', 'housing', 1035
  UNION ALL SELECT 'recycle', 'other', 1036
  UNION ALL SELECT 'id-card', 'transport', 1037
  UNION ALL SELECT 'battery-charging', 'transport', 1038
  UNION ALL SELECT 'warehouse', 'transport', 1039
  UNION ALL SELECT 'tickets', 'transport', 1040
  UNION ALL SELECT 'settings', 'transport', 1041
  UNION ALL SELECT 'droplet', 'transport', 1042
  UNION ALL SELECT 'funnel', 'transport', 1043
  UNION ALL SELECT 'disc', 'transport', 1044
  UNION ALL SELECT 'battery', 'transport', 1045
  UNION ALL SELECT 'triangle-alert', 'transport', 1046
  UNION ALL SELECT 'cog', 'transport', 1047
  UNION ALL SELECT 'shield-check', 'transport', 1048
  UNION ALL SELECT 'sparkles', 'transport', 1049
  UNION ALL SELECT 'baby', 'education', 1050
  UNION ALL SELECT 'backpack', 'education', 1051
  UNION ALL SELECT 'school', 'education', 1052
  UNION ALL SELECT 'blocks', 'education', 1053
  UNION ALL SELECT 'moon', 'education', 1054
  UNION ALL SELECT 'calendar-days', 'education', 1055
  UNION ALL SELECT 'languages', 'education', 1056
  UNION ALL SELECT 'code', 'education', 1057
  UNION ALL SELECT 'palette', 'education', 1058
  UNION ALL SELECT 'chess-knight', 'education', 1059
  UNION ALL SELECT 'book-open', 'education', 1060
  UNION ALL SELECT 'pencil', 'education', 1061
  UNION ALL SELECT 'tent', 'education', 1062
  UNION ALL SELECT 'snowflake', 'education', 1063
  UNION ALL SELECT 'award', 'education', 1064
  UNION ALL SELECT 'trophy', 'education', 1065
  UNION ALL SELECT 'boxes', 'shopping', 1066
  UNION ALL SELECT 'package', 'shopping', 1067
  UNION ALL SELECT 'zap', 'shopping', 1068
  UNION ALL SELECT 'percent', 'shopping', 1069
  UNION ALL SELECT 'truck', 'shopping', 1070
  UNION ALL SELECT 'bike', 'shopping', 1071
  UNION ALL SELECT 'megaphone', 'shopping', 1072
  UNION ALL SELECT 'trending-up', 'shopping', 1073
  UNION ALL SELECT 'tags', 'shopping', 1074
  UNION ALL SELECT 'newspaper', 'shopping', 1075
  UNION ALL SELECT 'monitor', 'shopping', 1076
  UNION ALL SELECT 'calculator', 'shopping', 1077
  UNION ALL SELECT 'store', 'shopping', 1078
  UNION ALL SELECT 'brush', 'shopping', 1079
  UNION ALL SELECT 'soup', 'other', 1080
  UNION ALL SELECT 'cylinder', 'other', 1081
  UNION ALL SELECT 'bone', 'other', 1082
  UNION ALL SELECT 'volleyball', 'other', 1083
  UNION ALL SELECT 'utensils', 'other', 1084
  UNION ALL SELECT 'link', 'other', 1085
  UNION ALL SELECT 'syringe', 'medical', 1086
  UNION ALL SELECT 'bug-off', 'medical', 1087
  UNION ALL SELECT 'stethoscope', 'medical', 1088
  UNION ALL SELECT 'scissors', 'medical', 1089
  UNION ALL SELECT 'soap-dispenser-droplet', 'medical', 1090
) AS s
JOIN icon_resources r ON r.resourceKey = CONCAT('category:', s.iconKey);

COMMIT;
