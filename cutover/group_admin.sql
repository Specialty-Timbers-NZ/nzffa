-- Branch admins are now called group admins. These change Specialty Timbers NZ's pages to
-- match, one at a time. Run them on the new site's database only, after the
-- import: the old site needs the old names until it's turned off.

-- 1. Each group's home page: the field that lists its group admins. Without
--    this only the group's secretary can open its pages. Check 16 in
--    checks.sql writes a line for each page; run it on the final copy of
--    the database and put its lines here.
--    Page 1285, the home page of groups 229 and 515, is one to look for:
--    UPDATE page_fields SET name = 'group_admin_access_reader_ids' WHERE page_id = ... AND name = 'branch_admin_access_reader_ids';

-- 2. Members page (1285): the three secretary login links.
UPDATE page_parts SET content = REPLACE(content, '"/branch_admin/229"', '"/group_admin/229"') WHERE page_id = 1285 AND name = 'extended';
UPDATE page_parts SET content = REPLACE(content, '"/branch_admin/515"', '"/group_admin/515"') WHERE page_id = 1285 AND name = 'extended';
UPDATE page_parts SET content = REPLACE(content, '"/branch_admin/230"', '"/group_admin/230"') WHERE page_id = 1285 AND name = 'extended';

-- 3. Secretary (9036): the link to the secretary area.
UPDATE page_parts SET content = REPLACE(content, '"/branch_admin/229"', '"/group_admin/229"') WHERE page_id = 9036 AND name = 'body';

-- 4. Group_admin dashboard (1537): the words of its links.
UPDATE page_parts SET content = REPLACE(content, '>Branch admin</r:admin_link>', '>Group admin</r:admin_link>') WHERE page_id = 1537 AND name = 'body';

-- 5. Updating Branch Officers (7765): the field's name in the instructions.
UPDATE page_parts SET content = REPLACE(content, 'branch_admin_access_reader_ids', 'group_admin_access_reader_ids') WHERE page_id = 7765 AND name = 'body';

-- 6. Setting up days and events (5656): the field's name in the
--    instructions. Look at its pictures too, which may show the old name.
UPDATE page_parts SET content = REPLACE(content, 'branch_admin_access_reader_ids', 'group_admin_access_reader_ids') WHERE page_id = 5656 AND name = 'body';

-- 7. Only once NZFFA's own site has moved: links to that site, which has
--    the old addresses until then. They go on working after it moves, so
--    these can wait. On 1537, check whether they should be to STNZ's groups.
-- UPDATE page_parts SET content = REPLACE(content, 'www.nzffa.org.nz/branch_admin/279"', 'www.nzffa.org.nz/group_admin/279"') WHERE page_id = 1537 AND name = 'body';
-- UPDATE page_parts SET content = REPLACE(content, 'www.nzffa.org.nz/branch_admin/237"', 'www.nzffa.org.nz/group_admin/237"') WHERE page_id = 1537 AND name = 'body';
-- UPDATE page_parts SET content = REPLACE(content, 'www.nzffa.org.nz/branch_admin/389"', 'www.nzffa.org.nz/group_admin/389"') WHERE page_id = 1537 AND name = 'body';
-- UPDATE page_parts SET content = REPLACE(content, 'www.nzffa.org.nz/branch_admin/312"', 'www.nzffa.org.nz/group_admin/312"') WHERE page_id = 1537 AND name = 'body';
-- UPDATE page_parts SET content = REPLACE(content, 'www.nzffa.org.nz/branch_admin/391"', 'www.nzffa.org.nz/group_admin/391"') WHERE page_id = 1537 AND name = 'body';
-- UPDATE page_parts SET content = REPLACE(content, 'www.nzffa.org.nz/branch_admin/390"', 'www.nzffa.org.nz/group_admin/390"') WHERE page_id = 1537 AND name = 'body';
-- UPDATE page_parts SET content = REPLACE(content, 'www.nzffa.org.nz/branch_admin/284"', 'www.nzffa.org.nz/group_admin/284"') WHERE page_id = 1537 AND name = 'body';
-- UPDATE page_parts SET content = REPLACE(content, 'www.nzffa.org.nz/branch_admin/348"', 'www.nzffa.org.nz/group_admin/348"') WHERE page_id = 1537 AND name = 'body';
-- UPDATE page_parts SET content = REPLACE(content, 'www.nzffa.org.nz/branch_admin/393&quot;', 'www.nzffa.org.nz/group_admin/393&quot;') WHERE page_id = 5656 AND name = 'body';
