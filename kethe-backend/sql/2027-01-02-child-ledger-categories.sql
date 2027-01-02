-- 先备份，暂停记账后在同一连接执行。包含归档账本，不修改账本名称或流水。
-- 依赖 2026-12-15-ledger-category-icons.sql。新模板已有 expense_family，重复执行跳过。
SET NAMES utf8mb4;
DROP TEMPORARY TABLE IF EXISTS child_ledger_targets, child_category_seed;
CREATE TEMPORARY TABLE child_ledger_targets (
  ledgerId BIGINT UNSIGNED PRIMARY KEY,
  userId INT NOT NULL
);
CREATE TEMPORARY TABLE child_category_seed (
  categoryType TINYINT UNSIGNED NOT NULL,
  systemKey VARCHAR(64) PRIMARY KEY,
  parentKey VARCHAR(64),
  name VARCHAR(12) NOT NULL,
  iconKey VARCHAR(64) NOT NULL,
  sortOrder INT UNSIGNED NOT NULL,
  oldKey VARCHAR(64)
) DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

INSERT INTO child_category_seed (categoryType, systemKey, parentKey, name, iconKey, sortOrder, oldKey) VALUES
  (1, 'expense_food', NULL, '餐饮', 'food', 1, NULL),
  (1, 'expense_food_milk', 'expense_food', '奶粉', 'cylinder', 1, NULL),
  (1, 'expense_food_puree', 'expense_food', '辅食', 'soup', 2, NULL),
  (1, 'expense_food_snack', 'expense_food', '零食', 'snack', 3, NULL),
  (1, 'expense_food_fruit', 'expense_food', '水果', 'fruit', 4, NULL),
  (1, 'expense_food_drinks', 'expense_food', '饮料', 'drinks', 5, NULL),
  (1, 'expense_food_meals', 'expense_food', '日常餐饮', 'utensils', 6, NULL),
  (1, 'expense_food_nutrition', 'expense_food', '营养品', 'healthcare', 7, NULL),
  (1, 'expense_clothes', NULL, '服饰', 'clothes', 2, NULL),
  (1, 'expense_clothes_tops', 'expense_clothes', '上衣', 'clothes', 1, NULL),
  (1, 'expense_clothes_pants', 'expense_clothes', '裤子', 'clothes', 2, NULL),
  (1, 'expense_clothes_skirts', 'expense_clothes', '裙子', 'clothes', 3, NULL),
  (1, 'expense_clothes_shoes', 'expense_clothes', '鞋子', 'footprints', 4, NULL),
  (1, 'expense_clothes_socks', 'expense_clothes', '帽袜', 'clothes', 5, NULL),
  (1, 'expense_clothes_underwear', 'expense_clothes', '内衣', 'clothes', 6, NULL),
  (1, 'expense_clothes_accessories', 'expense_clothes', '配饰', 'sparkles', 7, NULL),
  (1, 'expense_shopping', NULL, '购物', 'shopping', 3, NULL),
  (1, 'expense_shopping_daily', 'expense_shopping', '日用品', 'cart', 1, NULL),
  (1, 'expense_shopping_bath', 'expense_shopping', '洗护用品', 'soap-dispenser-droplet', 2, NULL),
  (1, 'expense_shopping_diapers', 'expense_shopping', '纸尿裤', 'baby', 3, NULL),
  (1, 'expense_shopping_bedding', 'expense_shopping', '床上用品', 'bed-double', 4, NULL),
  (1, 'expense_shopping_furniture', 'expense_shopping', '儿童家具', 'furniture', 5, NULL),
  (1, 'expense_shopping_devices', 'expense_shopping', '电子产品', 'phone', 6, NULL),
  (1, 'expense_toys', NULL, '玩具', 'blocks', 4, NULL),
  (1, 'expense_toys_blocks', 'expense_toys', '积木', 'blocks', 1, NULL),
  (1, 'expense_toys_puzzle', 'expense_toys', '益智玩具', 'chess-knight', 2, NULL),
  (1, 'expense_toys_plush', 'expense_toys', '毛绒玩具', 'pet', 3, NULL),
  (1, 'expense_toys_models', 'expense_toys', '模型', 'boxes', 4, NULL),
  (1, 'expense_toys_remote', 'expense_toys', '遥控玩具', 'private-car', 5, NULL),
  (1, 'expense_toys_outdoor', 'expense_toys', '户外玩具', 'volleyball', 6, NULL),
  (1, 'expense_game', NULL, '游戏', 'game', 5, NULL),
  (1, 'expense_game_purchase', 'expense_game', '游戏购买', 'game', 1, NULL),
  (1, 'expense_game_recharge', 'expense_game', '游戏充值', 'bonus', 2, NULL),
  (1, 'expense_game_membership', 'expense_game', '游戏会员', 'membership', 3, NULL),
  (1, 'expense_game_devices', 'expense_game', '游戏设备', 'monitor', 4, NULL),
  (1, 'expense_game_arcade', 'expense_game', '游戏厅', 'store', 5, NULL),
  (1, 'expense_family', NULL, '亲子', 'baby', 6, NULL),
  (1, 'expense_family_playground', 'expense_family', '游乐场', 'attraction-ticket', 1, NULL),
  (1, 'expense_family_zoo', 'expense_family', '动物园', 'pet', 2, NULL),
  (1, 'expense_family_activities', 'expense_family', '亲子活动', 'party', 3, NULL),
  (1, 'expense_family_travel', 'expense_family', '亲子旅行', 'travel', 4, NULL),
  (1, 'expense_family_camping', 'expense_family', '露营', 'tent', 5, NULL),
  (1, 'expense_family_movie', 'expense_family', '电影', 'movie', 6, NULL),
  (1, 'expense_family_photo', 'expense_family', '儿童摄影', 'image', 7, NULL),
  (1, 'expense_education', NULL, '教育', 'education', 7, NULL),
  (1, 'expense_education_tuition', 'expense_education', '学费', 'tuition', 1, NULL),
  (1, 'expense_education_textbook', 'expense_education', '教材', 'books', 2, 'expense_supplies_textbook'),
  (1, 'expense_education_reading', 'expense_education', '课外书', 'book-open', 3, 'expense_supplies_reading'),
  (1, 'expense_education_stationery', 'expense_education', '文具', 'pencil', 4, 'expense_supplies_stationery'),
  (1, 'expense_education_devices', 'expense_education', '学习设备', 'phone', 5, 'expense_supplies_devices'),
  (1, 'expense_education_exams', 'expense_education', '考试竞赛', 'exams', 6, NULL),
  (1, 'expense_interests', NULL, '兴趣培训', 'palette', 8, NULL),
  (1, 'expense_interests_tutoring', 'expense_interests', '学科辅导', 'training', 1, 'expense_courses_tutoring'),
  (1, 'expense_interests_language', 'expense_interests', '外语', 'languages', 2, 'expense_courses_language'),
  (1, 'expense_interests_music', 'expense_interests', '音乐', 'music', 3, NULL),
  (1, 'expense_interests_art', 'expense_interests', '美术', 'palette', 4, NULL),
  (1, 'expense_interests_dance', 'expense_interests', '舞蹈', 'footprints', 5, NULL),
  (1, 'expense_interests_sports', 'expense_interests', '体育', 'fitness', 6, NULL),
  (1, 'expense_interests_programming', 'expense_interests', '编程', 'code', 7, 'expense_courses_programming'),
  (1, 'expense_interests_chess', 'expense_interests', '棋类', 'chess-knight', 8, NULL),
  (1, 'expense_campus', NULL, '校园生活', 'school', 9, NULL),
  (1, 'expense_campus_meals', 'expense_campus', '餐费', 'food', 1, NULL),
  (1, 'expense_campus_uniform', 'expense_campus', '校服', 'clothes', 2, NULL),
  (1, 'expense_campus_dormitory', 'expense_campus', '住宿费', 'accommodation', 3, NULL),
  (1, 'expense_campus_bus', 'expense_campus', '校车费', 'bus', 4, NULL),
  (1, 'expense_campus_fees', 'expense_campus', '班费', 'fee', 5, NULL),
  (1, 'expense_campus_activities', 'expense_campus', '研学活动', 'travel', 6, NULL),
  (1, 'expense_childcare', NULL, '托育', 'baby', 10, NULL),
  (1, 'expense_childcare_early', 'expense_childcare', '早教', 'blocks', 1, NULL),
  (1, 'expense_childcare_nursery', 'expense_childcare', '托儿所', 'baby', 2, NULL),
  (1, 'expense_childcare_noon', 'expense_childcare', '午托', 'lunch', 3, NULL),
  (1, 'expense_childcare_evening', 'expense_childcare', '晚托', 'moon', 4, NULL),
  (1, 'expense_childcare_vacation', 'expense_childcare', '寒暑假托管', 'calendar-days', 5, NULL),
  (1, 'expense_childcare_nanny', 'expense_childcare', '保姆', 'homestay', 6, NULL),
  (1, 'expense_medical', NULL, '医疗健康', 'medical', 11, NULL),
  (1, 'expense_medical_consultation', 'expense_medical', '看病', 'outpatient', 1, NULL),
  (1, 'expense_medical_medicine', 'expense_medical', '药品', 'medicine', 2, NULL),
  (1, 'expense_medical_vaccine', 'expense_medical', '疫苗', 'syringe', 3, NULL),
  (1, 'expense_medical_checkup', 'expense_medical', '体检', 'stethoscope', 4, NULL),
  (1, 'expense_medical_dental', 'expense_medical', '牙科', 'brush', 5, NULL),
  (1, 'expense_medical_vision', 'expense_medical', '视力', 'healthcare', 6, NULL),
  (1, 'expense_medical_inpatient', 'expense_medical', '住院', 'hospital', 7, NULL),
  (1, 'expense_transport', NULL, '交通出行', 'transport', 12, NULL),
  (1, 'expense_transport_public', 'expense_transport', '公交地铁', 'bus', 1, NULL),
  (1, 'expense_transport_taxi', 'expense_transport', '打车', 'taxi', 2, NULL),
  (1, 'expense_transport_pickup', 'expense_transport', '接送', 'private-car', 3, NULL),
  (1, 'expense_transport_bike', 'expense_transport', '自行车', 'bike', 4, NULL),
  (1, 'expense_transport_stroller', 'expense_transport', '儿童推车', 'cart', 5, NULL),
  (1, 'expense_sports', NULL, '运动', 'fitness', 13, NULL),
  (1, 'expense_sports_equipment', 'expense_sports', '运动装备', 'fitness', 1, NULL),
  (1, 'expense_sports_ball', 'expense_sports', '球类', 'volleyball', 2, NULL),
  (1, 'expense_sports_swimming', 'expense_sports', '游泳', 'droplets', 3, NULL),
  (1, 'expense_sports_skateboard', 'expense_sports', '滑板', 'footprints', 4, NULL),
  (1, 'expense_sports_cycling', 'expense_sports', '骑行', 'bike', 5, NULL),
  (1, 'expense_sports_venue', 'expense_sports', '场地费', 'fee', 6, NULL),
  (1, 'expense_social', NULL, '社交', 'handshake', 14, NULL),
  (1, 'expense_social_birthday', 'expense_social', '同学生日', 'party', 1, NULL),
  (1, 'expense_social_gathering', 'expense_social', '朋友聚会', 'treat', 2, NULL),
  (1, 'expense_social_gifts', 'expense_social', '赠送礼物', 'present', 3, NULL),
  (1, 'expense_social_favors', 'expense_social', '人情往来', 'handshake', 4, NULL),
  (1, 'expense_allowance', NULL, '零花钱', 'red-packet', 15, NULL),
  (1, 'expense_allowance_daily', 'expense_allowance', '日常零花钱', 'gift-money', 1, NULL),
  (1, 'expense_allowance_living', 'expense_allowance', '生活费', 'finance', 2, NULL),
  (1, 'expense_allowance_reward', 'expense_allowance', '奖励', 'award', 3, NULL),
  (1, 'expense_allowance_holiday', 'expense_allowance', '节日红包', 'red-packet', 4, NULL),
  (1, 'expense_milestones', NULL, '成长纪念', 'sprout', 16, NULL),
  (1, 'expense_milestones_birthday', 'expense_milestones', '生日', 'party', 1, NULL),
  (1, 'expense_milestones_month', 'expense_milestones', '满月', 'moon', 2, NULL),
  (1, 'expense_milestones_year', 'expense_milestones', '周岁', 'calendar-days', 3, NULL),
  (1, 'expense_milestones_album', 'expense_milestones', '成长相册', 'image', 4, NULL),
  (1, 'expense_milestones_souvenir', 'expense_milestones', '纪念品', 'souvenir', 5, NULL),
  (1, 'expense_insurance', NULL, '保险保障', 'insurance', 17, NULL),
  (1, 'expense_insurance_health', 'expense_insurance', '医保', 'healthcare', 1, NULL),
  (1, 'expense_insurance_accident', 'expense_insurance', '意外险', 'shield-check', 2, NULL),
  (1, 'expense_insurance_medical', 'expense_insurance', '医疗险', 'medical', 3, NULL),
  (1, 'expense_insurance_illness', 'expense_insurance', '重疾险', 'hospital', 4, NULL),
  (1, 'expense_insurance_education', 'expense_insurance', '教育金保险', 'education', 5, NULL),
  (1, 'expense_other', NULL, '其他支出', 'other', 18, NULL),
  (2, 'income_lucky', NULL, '压岁钱', 'red-packet', 1, NULL),
  (2, 'income_gift', NULL, '礼金', 'gift-money', 2, NULL),
  (2, 'income_elders', NULL, '长辈赠予', 'present', 3, NULL),
  (2, 'income_scholarship', NULL, '奖学金', 'trophy', 4, NULL),
  (2, 'income_grant', NULL, '助学金', 'charity', 5, NULL),
  (2, 'income_childcare', NULL, '育儿补贴', 'baby', 6, NULL),
  (2, 'income_subsidy', NULL, '教育补贴', 'bonus', 7, NULL),
  (2, 'income_reimbursement', NULL, '医疗报销', 'medical', 8, NULL),
  (2, 'income_resale', NULL, '闲置出售', 'store', 9, NULL),
  (2, 'income_other', NULL, '其他收入', 'other', 10, NULL);

-- 与新建账本一致，缺失或停用的图标使用默认图标，避免漏插分类。
UPDATE child_category_seed s
LEFT JOIN icon_scene_options i ON i.scene = 'category' AND i.iconKey = s.iconKey AND i.isEnabled = 1
JOIN icon_scene_options fallback ON fallback.scene = 'category' AND fallback.isDefault = 1 AND fallback.isEnabled = 1
SET s.iconKey = fallback.iconKey
WHERE i.id IS NULL;

START TRANSACTION;

INSERT INTO child_ledger_targets (ledgerId, userId)
SELECT l.id, l.userId
FROM ledgers l
WHERE l.templateId = 'education'
  AND NOT EXISTS (
    SELECT 1 FROM categories c
    WHERE c.ledgerId = l.id AND c.systemKey = 'expense_family'
  );

-- 先补一级分类和收入。沿用系统标识的分类保留启用状态、备注和用户修改的名称。
INSERT INTO categories (userId, ledgerId, categoryType, systemKey, name, iconId, sortOrder, isSystemDefault)
SELECT t.userId, t.ledgerId, s.categoryType, s.systemKey, s.name, i.id, s.sortOrder, 1
FROM child_ledger_targets t
CROSS JOIN child_category_seed s
JOIN icon_scene_options i ON i.scene = 'category' AND i.iconKey = s.iconKey
LEFT JOIN categories c ON c.ledgerId = t.ledgerId AND c.systemKey = s.systemKey
WHERE s.parentKey IS NULL AND c.id IS NULL
ORDER BY t.ledgerId, s.categoryType, s.sortOrder;

-- 书本文具和课程培训中可直接对应的子分类原地迁移，保留 ID。
UPDATE categories c
JOIN child_ledger_targets t ON t.ledgerId = c.ledgerId
JOIN child_category_seed s ON s.oldKey = c.systemKey
JOIN categories p ON p.ledgerId = c.ledgerId AND p.systemKey = s.parentKey
LEFT JOIN categories existing ON existing.ledgerId = c.ledgerId AND existing.systemKey = s.systemKey
SET c.parentId = p.id, c.systemKey = s.systemKey
WHERE c.isSystemDefault = 1 AND existing.id IS NULL;

UPDATE categories c
JOIN child_ledger_targets t ON t.ledgerId = c.ledgerId
JOIN child_category_seed s ON s.systemKey = c.systemKey
SET c.sortOrder = s.sortOrder,
    c.name = IF(c.systemKey = 'expense_interests' AND c.name = '兴趣培养', s.name, c.name)
WHERE c.isSystemDefault = 1;

INSERT INTO categories (userId, ledgerId, categoryType, parentId, systemKey, name, iconId, sortOrder, isSystemDefault)
SELECT t.userId, t.ledgerId, s.categoryType, p.id, s.systemKey, s.name, i.id, s.sortOrder, 1
FROM child_ledger_targets t
JOIN categories p ON p.ledgerId = t.ledgerId
JOIN child_category_seed s ON s.parentKey = p.systemKey
JOIN icon_scene_options i ON i.scene = 'category' AND i.iconKey = s.iconKey
LEFT JOIN categories c ON c.ledgerId = t.ledgerId AND c.systemKey = s.systemKey
WHERE c.id IS NULL
ORDER BY t.ledgerId, p.id, s.sortOrder;

-- 保留旧层级供历史报表使用。仍有自定义子分类的旧父分类保持原状态。
UPDATE categories c
JOIN child_ledger_targets t ON t.ledgerId = c.ledgerId
JOIN categories p ON p.id = c.parentId
SET c.isEnabled = 0
WHERE c.isSystemDefault = 1 AND p.systemKey IN (
  'expense_tuition', 'expense_courses', 'expense_supplies', 'expense_activities', 'expense_exams'
);

UPDATE categories p
JOIN child_ledger_targets t ON t.ledgerId = p.ledgerId
LEFT JOIN categories child ON child.parentId = p.id AND child.isSystemDefault = 0 AND child.deletedAt IS NULL
SET p.isEnabled = 0
WHERE p.isSystemDefault = 1 AND child.id IS NULL AND p.systemKey IN (
  'expense_tuition', 'expense_courses', 'expense_supplies', 'expense_activities', 'expense_exams'
);

SELECT COUNT(*) AS refreshedLedgers FROM child_ledger_targets;
COMMIT;
DROP TEMPORARY TABLE child_ledger_targets, child_category_seed;
