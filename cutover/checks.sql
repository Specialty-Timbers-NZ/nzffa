-- Read-only checks on a copy of STNZ's old MySQL database, before cutover.
-- None of these change anything. Run them on the copy, not on the live
-- database, and keep the results with the cutover notes: several decisions
-- in CUTOVER.md wait on these numbers. They show counts and group ids, not
-- members' details.

-- 1. The old settings the cutover reads (settings.yml from:, levels.yml
--    from_setting:, groups.yml from_setting:).
SELECT `key`, `value` FROM config
WHERE `key` LIKE 'stnz.%' OR `key` LIKE 'nzffa.%' OR `key` LIKE 'reader.%'
ORDER BY `key`;

-- 2. The groups those settings name, to check each is the group we think.
SELECT g.id, g.name, g.ancestry, c.`key`
FROM config c JOIN `groups` g ON g.id = c.`value`
WHERE c.`key` LIKE 'stnz.%group_id'
ORDER BY c.`key`;

-- 3. Readers in each officer group: is a "Member roles" group worth making?
SELECT c.`key`, COUNT(m.id) AS readers
FROM config c LEFT JOIN memberships m ON m.group_id = c.`value`
WHERE c.`key` IN ('stnz.councillors_group_id', 'stnz.presidents_group_id', 'stnz.treasurers_group_id',
                  'stnz.newsletter_editors_group_id', 'stnz.secretarys_group_id')
GROUP BY c.`key`;

-- 4. The marketplace group's levy account codes.
SELECT id, name, account_codes FROM `groups`
WHERE id = (SELECT `value` FROM config WHERE `key` = 'stnz.fft_marketplace_group_id');

-- 5. Special cases inherited from NZFFA, by code.
SELECT special_cases, COUNT(*) AS readers
FROM readers WHERE special_cases IS NOT NULL AND special_cases <> ''
GROUP BY special_cases ORDER BY readers DESC;

-- 6. Placeholder email addresses inherited from NZFFA.
SELECT COUNT(*) AS placeholder_emails FROM readers WHERE email REGEXP '^[0-9]+@nzffa\\.org\\.nz$';

-- 7. Subscriptions and orders: STNZ has levied no one, so these should be
--    NZFFA-era history only. Check none has a business size or is recent.
SELECT COUNT(*) AS subscriptions, SUM(business_size IS NOT NULL AND business_size <> '') AS with_business_size,
       MAX(created_at) AS newest FROM subscriptions;
SELECT COUNT(*) AS orders, MAX(created_at) AS newest, SUM(needs_xero_update = 1) AS needs_xero_update FROM orders;

-- 8. Page permissions stored under a page subclass.
SELECT permitted_type, COUNT(*) FROM permissions
WHERE permitted_type NOT IN ('Page', 'Message')
GROUP BY permitted_type;

-- 9. Restricted pages: the pages below them become members-only for the
--    first time. List them for Dean to check with STNZ.
SELECT p.id, p.title, p.slug, COUNT(*) AS groups
FROM pages p JOIN permissions pm ON pm.permitted_id = p.id AND pm.permitted_type = 'Page'
GROUP BY p.id, p.title, p.slug ORDER BY p.id;

-- 10. Layouts the nested layout change affects, and any Haml.
SELECT id, name FROM layouts
WHERE content REGEXP 'r:(layout|if_layout|unless_layout|body)'
  AND name IN (SELECT DISTINCT SUBSTRING_INDEX(SUBSTRING_INDEX(content, 'r:inside_layout name="', -1), '"', 1)
               FROM layouts WHERE content LIKE '%r:inside_layout%');
SELECT id, name, content_type FROM layouts WHERE content_type LIKE '%haml%';
SELECT COUNT(*) AS haml_parts FROM page_parts WHERE filter_id LIKE '%haml%';

-- 11. Gravatar mentions to reword (readers upload photos now).
SELECT 'message' AS kind, id, subject AS title FROM messages WHERE body LIKE '%gravatar%'
UNION ALL
SELECT 'page part', page_id, name FROM page_parts WHERE content LIKE '%gravatar%';

-- 12. The forum: how much there is, which forums have groups, and the pages
--     and messages using its files or listing its topics.
SELECT (SELECT COUNT(*) FROM forums) AS forums, (SELECT COUNT(*) FROM topics) AS topics, (SELECT COUNT(*) FROM posts) AS posts,
       (SELECT COUNT(*) FROM post_attachments) AS files, (SELECT COUNT(*) FROM topics WHERE forum_id IS NULL) AS topics_without_a_forum;
SELECT f.id, f.name, COUNT(p.id) AS `groups`
FROM forums f LEFT JOIN permissions p ON p.permitted_id = f.id AND p.permitted_type = 'Forum'
GROUP BY f.id, f.name ORDER BY f.id;
SELECT 'message' AS kind, id, subject AS title FROM messages WHERE body LIKE '%post_attachments/%'
UNION ALL
SELECT 'page part', page_id, name FROM page_parts
WHERE content LIKE '%post_attachments/%' OR content REGEXP 'forum:(topics|posts):(latest|each)';

-- 13. Stylesheets and scripts that use a filter (Sass, SCSS or Coffee).
SELECT p.class_name, p.slug, pp.filter_id, pp.content LIKE '%compass%' AS mentions_compass
FROM page_parts pp JOIN pages p ON p.id = pp.page_id
WHERE p.class_name IN ('StylesheetPage', 'JavascriptPage') AND pp.filter_id <> ''
ORDER BY p.class_name, p.slug;

-- 14. Pages of the search type, and the parts, layouts and snippets with
--     tags for search, menus, related pages and HTML elements.
SELECT id, slug, status_id FROM pages WHERE class_name = 'SearchPage';
SELECT 'page part' AS kind, page_id AS id, name FROM page_parts
WHERE content REGEXP '<r:(search|nav|related_pages|highlight|truncate_and_strip|div|span|p|a|li|ul|img|h[1-6]|section|article)[ :/>]'
UNION ALL
SELECT 'layout', id, name FROM layouts
WHERE content REGEXP '<r:(search|nav|related_pages|highlight|truncate_and_strip|div|span|p|a|li|ul|img|h[1-6]|section|article)[ :/>]'
UNION ALL
SELECT 'snippet', id, name FROM snippets
WHERE content REGEXP '<r:(search|nav|related_pages|highlight|truncate_and_strip|div|span|p|a|li|ul|img|h[1-6]|section|article)[ :/>]';

-- 14a. Google's search box.
SELECT page_id, name FROM page_parts WHERE content LIKE '%cse.google%' OR content LIKE '%gcse%';
SELECT id, name FROM layouts WHERE content LIKE '%cse.google%' OR content LIKE '%gcse%';
SELECT id, name FROM snippets WHERE content LIKE '%cse.google%' OR content LIKE '%gcse%';

-- 15. Pages of the ReaderPage type, the settings pages could show, and
--     everything with a tag for membership, officers, branches, menus by
--     descendant, fragment caching or settings.
SELECT id, slug, status_id FROM pages WHERE class_name = 'ReaderPage';
SELECT 'page part' AS kind, page_id AS id, name FROM page_parts WHERE content REGEXP '<r:(cache|config:setting|branch(es)?|action_groups?|secretary|president|councillor|newsletter_editor|treasurer|hello_or_login|hello_or_blank|register|admin_link|recipient:subscription_[a-z_]+|absolutize_relative_links|(if|unless)_descendant_or_self|child_with_corresponding_slug)[ :/>]'
UNION ALL
SELECT 'layout', id, name FROM layouts WHERE content REGEXP '<r:(cache|config:setting|branch(es)?|action_groups?|secretary|president|councillor|newsletter_editor|treasurer|hello_or_login|hello_or_blank|register|admin_link|recipient:subscription_[a-z_]+|absolutize_relative_links|(if|unless)_descendant_or_self|child_with_corresponding_slug)[ :/>]'
UNION ALL
SELECT 'snippet', id, name FROM snippets WHERE content REGEXP '<r:(cache|config:setting|branch(es)?|action_groups?|secretary|president|councillor|newsletter_editor|treasurer|hello_or_login|hello_or_blank|register|admin_link|recipient:subscription_[a-z_]+|absolutize_relative_links|(if|unless)_descendant_or_self|child_with_corresponding_slug)[ :/>]'
UNION ALL
SELECT 'message', id, subject FROM messages WHERE body REGEXP '<r:(cache|config:setting|branch(es)?|action_groups?|secretary|president|councillor|newsletter_editor|treasurer|hello_or_login|hello_or_blank|register|admin_link|recipient:subscription_[a-z_]+|absolutize_relative_links|(if|unless)_descendant_or_self|child_with_corresponding_slug)[ :/>]';

-- 16. What still says branch admin, which is now group admin (group_admin.sql).
--     The first query writes the change for each home page's field, a line
--     per page; the second lists the pages, layouts, snippets and messages
--     with the old field name, address or words. Both find nothing once
--     every line has been run.
SELECT p.id, p.title, CONCAT('UPDATE page_fields SET name = ''group_admin_access_reader_ids'' WHERE page_id = ', p.id,
       ' AND name = ''branch_admin_access_reader_ids'';') AS to_run
FROM page_fields f JOIN pages p ON p.id = f.page_id WHERE f.name = 'branch_admin_access_reader_ids' ORDER BY p.id;
SELECT 'page part' AS kind, page_id AS id, name FROM page_parts WHERE LOWER(content) LIKE '%branch\_admin%' OR LOWER(content) LIKE '%branch admin%'
UNION ALL
SELECT 'layout', id, name FROM layouts WHERE LOWER(content) LIKE '%branch\_admin%' OR LOWER(content) LIKE '%branch admin%'
UNION ALL
SELECT 'snippet', id, name FROM snippets WHERE LOWER(content) LIKE '%branch\_admin%' OR LOWER(content) LIKE '%branch admin%'
UNION ALL
SELECT 'message', id, subject FROM messages WHERE LOWER(body) LIKE '%branch\_admin%' OR LOWER(body) LIKE '%branch admin%';

-- 17. Everything with a tag under its old name (CUTOVER.md, section 3). The
--     last column marks parts with r:url inside a list of assets, where it's
--     the file's address: look at those by hand.
SELECT 'page part' AS kind, page_id AS id, name, content LIKE '%<r:assets:%' AND content LIKE '%<r:url%' AS by_hand FROM page_parts WHERE content REGEXP '<r:(url|if_url|unless_url|navigation[^>]* urls|comment|meta|rfc1123_date|tbdoy|truncate|recipient:edit_url|assets:(top_padding|width|height|caption|asset_file_name|asset_content_type|asset_file_size|id|filename|image|flash|thumbnail|url|link|extension|if_content_type|page:title|page:url|title))[ :=/>]'
UNION ALL
SELECT 'layout', id, name, content LIKE '%<r:assets:%' AND content LIKE '%<r:url%' FROM layouts WHERE content REGEXP '<r:(url|if_url|unless_url|navigation[^>]* urls|comment|meta|rfc1123_date|tbdoy|truncate|recipient:edit_url|assets:(top_padding|width|height|caption|asset_file_name|asset_content_type|asset_file_size|id|filename|image|flash|thumbnail|url|link|extension|if_content_type|page:title|page:url|title))[ :=/>]'
UNION ALL
SELECT 'snippet', id, name, content LIKE '%<r:assets:%' AND content LIKE '%<r:url%' FROM snippets WHERE content REGEXP '<r:(url|if_url|unless_url|navigation[^>]* urls|comment|meta|rfc1123_date|tbdoy|truncate|recipient:edit_url|assets:(top_padding|width|height|caption|asset_file_name|asset_content_type|asset_file_size|id|filename|image|flash|thumbnail|url|link|extension|if_content_type|page:title|page:url|title))[ :=/>]'
UNION ALL
SELECT 'message', id, subject, body LIKE '%<r:assets:%' AND body LIKE '%<r:url%' FROM messages WHERE body REGEXP '<r:(url|if_url|unless_url|navigation[^>]* urls|comment|meta|rfc1123_date|tbdoy|truncate|recipient:edit_url|assets:(top_padding|width|height|caption|asset_file_name|asset_content_type|asset_file_size|id|filename|image|flash|thumbnail|url|link|extension|if_content_type|page:title|page:url|title))[ :=/>]';

-- 18. Members and registered readers, for members.rb (CUTOVER.md, step 5),
--     which works these out again on the new site: readers and those who
--     haven't confirmed, current members, and registrations by day around
--     the opening on 14 July 2025. Times are stored in UTC, so New
--     Zealand's day began at noon the day before.
SELECT COUNT(*) AS readers, SUM(activated_at IS NULL) AS unconfirmed,
       SUM(created_at >= '2025-07-13 12:00:00') AS since_opening FROM readers;
SELECT COUNT(DISTINCT reader_id) AS current_members FROM memberships WHERE group_id = 515;
SELECT DATE(created_at) AS day, COUNT(*) AS registered FROM readers
WHERE created_at >= '2025-06-01' AND created_at < '2025-08-01' GROUP BY DATE(created_at) ORDER BY day;
SELECT COUNT(DISTINCT r.id) AS for_the_registered_group
FROM readers r JOIN memberships n ON n.reader_id = r.id AND n.group_id = 230
WHERE r.created_at >= '2025-07-13 12:00:00' AND r.activated_at IS NOT NULL
  AND r.id NOT IN (SELECT reader_id FROM memberships WHERE reader_id IS NOT NULL AND group_id IN (515, 519, 229, 517, 518, 520, 521, 522, 523, 525, 237, 312, 284))
  AND r.id NOT IN (SELECT reader_id FROM subscriptions WHERE reader_id IS NOT NULL);
