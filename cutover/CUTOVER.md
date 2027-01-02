# Specialty Timbers NZ's move to Rails 8

How STNZ's site moves from the Rails 2.3 code on `production` to Radiant 8
and the Rails 8 gems: the reader, layouts, membership manager, Windcave and
marketplace. The gems are the same for every organisation; everything that
is STNZ's own is in this folder.

STNZ hasn't levied any member yet. Its member database was inherited from
NZFFA, so the subscriptions and orders in it are NZFFA-era history, and its
own business details were never put in the old code.

| File | What it holds |
|---|---|
| `settings.yml` | every Radiant setting, with its value, the old setting it's copied from, or a decision still to make |
| `levels.yml` | the one level, at $0 |
| `groups.yml` | the reader groups the membership manager uses |
| `members.rb` | gives current members a $0 subscription, makes the Registered group, and leaves out the subscriptions and orders inherited from NZFFA |
| `checks.sql` | read-only checks on a copy of the old database |
| `check_settings.rb` | checks `settings.yml` against the membership manager's and `radiant_xero`'s lists of settings, and lists what's still to decide: `ruby -I path/to/Radiant-membership-manager-extension/lib -I path/to/radiant-xero/lib cutover/check_settings.rb` |
| `new_look/` | the new look and the tidy-up of layouts, snippets and stylesheets, with `apply.rb`, which puts them in place |
| `search.rb` | puts the site's own search in place of Google's and the old extension's |
| `radius_tags.rb` | takes out the plain `<span>`s and `<!-- -->` that kept CKEditor 4 from changing Radius tags |
| `backup/` | downloads a weekly backup of the new site, and puts one back; see its README |
| `own_links.rb` | lists links and pictures that have the site's own full address, to shorten; it changes nothing |

Still to come, as the port gets there: the Rails 8 site app itself (once
Radiant settles how sites are made, radiant/radiant#466), and the import
task that reads the old database into the new tables (once the membership
manager's engine has them).

## 1. Before cutover

1. Take a copy of the old database and run `checks.sql` on the copy.
2. Settle every `decide:` in `settings.yml`, `levels.yml` and `groups.yml`
   with STNZ, using the check results. They include:
   - **Business details**: postal address, phone, bank account, GST number,
     logo, member number label.
   - **Members and registered readers** (check 18): how many there are, how
     many haven't confirmed their email address, and when registrations
     began. Show Dean the counts before going on.
   - **Inherited NZFFA data** (checks 5–7): which special cases STNZ keeps;
     what to do with `@nzffa.org.nz` placeholder addresses; set
     `membership.xero.invoices_since` to the cutover date so no NZFFA-era
     order goes to STNZ's Xero.
   - **Card surcharge**: the old code charged 2.3%. Check STNZ's card fees
     and NZ surcharge law at the time.
   - **Page permissions under page subclasses** (check 8): the old site
     ignored them. Convert them to `Page`, which restricts those pages for
     the first time, or drop them.
   - **Pages that become members-only** (check 9): pages now inherit the
     groups of the pages above them; the old site went by each page's own
     groups. List the pages below restricted ones and check them with STNZ.
3. Ask Windcave for REST API credentials (replacing PxPay 1.0), and confirm
   the UAT host, Basic auth and session states. Test on staging with
   `windcave.test_mode?` on (Windcave's test host, no card charged).

## 2. The server

- **MySQL.** The gems were tested on MySQL 8.4 on 30 December 2026. Before
  cutover:
  - Check which version of MySQL or MariaDB the server runs
    (`SELECT VERSION();`). If it isn't MySQL 8, run Radiant's and the gems'
    tests on that version first.
  - The site's Radiant must include radiant/radiant#530. Without it, settings
    with long names or values can't be saved, so the membership manager can't
    be installed, and on MySQL 5.7 or newer `r:children` gives an error.
  - Run Radiant's own migrations before any gem's.
  - MySQL can't undo a migration that stops part way: back up the database
    before running them.
- Install libvips for readers' photos and forum pictures (`apt install libvips42`, or
  `libvips42t64` on newer Ubuntu).
- The site's Gemfile includes `radiant_windcave` (the payment provider
  extension); `settings.yml` chooses it in `membership.payment_provider`.
- The Gemfile includes `radiant_xero` too if STNZ is to use Xero for
  memberships. Without it, nothing mentions Xero and orders stay on the
  site. It can be added later.
- Two-step login for the admin, `radiant_two_step`. Copy and run its migration.
  It changes nothing until people are asked to use it (see "After cutover").
  - Keep a safe copy of the site's `secret_key_base`, and take it along if the
    site moves again. Without it, the codes from people's phones can't be
    checked.
  - The server's clock has to be right, to within half a minute (`timedatectl`).
- Choose where uploads live (`config/storage.yml`): local disk on one
  server, or a cloud service.
- Let the web server take uploads of 100 MB (nginx: `client_max_body_size
  100m;`). Radiant makes a picture over `assets.max_asset_size` smaller, but
  only if it gets past the web server, whose own limit may be lower. It takes
  pictures of up to 50 MB, and one form can send several files.
- Rails credentials (never in this repository):
  - `windcave:` REST API `username` and `api_key`
  - `xero:` the Xero app's client id and secret
  - `active_record_encryption:` keys for the Xero tokens
    (`bin/rails db:encryption:init`)

- Copy the old server's asset files, for step 9.
- **Backups.** Before the site goes live:
  - Turn on SiteHost's daily backups of the new server.
  - Set up `backup/` (its README has the steps), make a backup, and restore it
    once into an empty database and folder.

## 3. Cutover

1. Put the old site into maintenance and take the final database copy.
2. Run the import into the new site (task to come). It copies readers with
   `crypted_password` and `password_salt` unchanged: old passwords are
   checked and replaced with bcrypt at each reader's next sign-in, so send
   **no** password reset email. The marketplace
   group's readers stay as they are.
   The membership manager's migration keeps the old tables and rows and
   adds generic columns; the import then fills them and removes the old
   ones:
   - readers: `nzffa_membership_id` → `membership_id`, kept but not shown
     (`membership.own_member_numbers?` is off).
   - subscriptions and orders: step 5 leaves out what was inherited from
     NZFFA, so nothing is copied. Remove `business_size`, `belong_to_fft`,
     `membership_type` and `term`, and `annual_levy` and `account_codes`
     from groups.
3. Check the groups against `groups.yml`. None of them moves.
4. Apply `settings.yml` and `levels.yml`.
   Then open Readers → Special cases. It lists the old codes typed on readers,
   inherited from NZFFA, and how many readers each is on (`checks.sql` counts
   them on the old site). STNZ decides which to keep: "Add a special case for
   it" gives it to everyone with that code. The rest do nothing.
5. Members and registered readers. Back up the database. Run `bin/rails runner
   cutover/members.rb` to see the counts, and show them to Dean. Then run it
   again with `APPLY=1` in front. It does everything or nothing, and sends no
   emails:
   - each current member of 515 gets a $0 subscription, so the Re-apply button
     keeps them in it. Between July and December, press **Renew everyone** on
     Readers → Subscriptions once it's done, for the next year;
   - the subscriptions and orders inherited from NZFFA are left out of the new
     site. The old database keeps them;
   - the Registered group is made, with only readers who registered on or after
     14 July 2025, are in the newsletter group, have confirmed their address,
     and have never been a member, resigned or unsubscribed. Check that date
     against the registrations by day it shows;
   - page 9034 (Membership application) keeps the rules, with a link to the new
     application form in place of the old one. Pages that link to it still work.
     Page 9035, where the old form went afterwards, can then go;
   - page 1454 (Membership) says people "can" receive the newsletter, not
     "will". The registration form's own words are the "Registration page
     words" setting (`reader.registration_words` in `settings.yml`);
   - the account emails show a password only when someone else registered the
     reader, and the emails' layout has STNZ's name as its title;
   - nobody is added to the newsletter group.
   Copy `locales/en.yml` here into the new site's `config/locales/` (the
   membership pages' own wording). Carry over the site's own locale texts
   from `config/locales/en.yml`
   (password_reset_instructions, dashboard.introduction, is_free_and_quick,
   forgotten_password, nickname_or_email "Email address",
   form_notes.account.*). Model labels and messages now go under
   `activerecord.attributes."radiant_reader/reader"` and the like, not
   `reader`.
6. In the site's `/css/subscription-form.css` stylesheet page, which the
   printed invoice and renewal form load, rename the classes
   `nzffa-logo-box` → `logo-box`, `nzffa-logo` → `logo`,
   `nzffa-address` → `org-address` and `nzffa-contact-details` →
   `org-contact-details`.
7. Set `reader.layout`.
   There's one form or page for each job now (26 December 2026):
   registration is `/account/register`, the account page `/account`, contact
   details `/account/edit_profile`, and the email address and password
   `/account/preferences`. The old `/become-a-member`, `/membership/register`,
   `/membership/details` and `/membership/update` go to them, so links in
   pages still work.
   Step 15 changes STNZ's member layout to match.
8. The forum (gem `radiant_forum`):
   - Copy and run its migrations. The old tables and their rows stay, and
     old discussions keep every answer as a reply. New replies can have
     comments.
   - Copy the old server's `shared/post_attachments` folder across and run
     `rake "radiant_forum:import_files[/path/to/post_attachments]"`. Look at
     the files it lists as missing.
   - The settings keep their old names. Set `forum.layout`, and check that
     layout has `<r:forum_css />`, `<r:forum_js />` and `<r:content />`. Its
     `signals` part, for messages, is shown by step 15.
   - **To decide:** what STNZ calls its forum (`forum.name` in
     `settings.yml`). The live site says "NZFFA Archives", from the shared
     old code.
   - Its colours are in `new_look/page-styles.css`, put in place at step 15.
     The old forum rules are gone from `2016-style.css`.
   - New: a category with groups can email its new posts to them. It's off
     until ticked on the category's edit page. Links in the emails need
     `site.host`, and the sender is `email.address`.
   - New: people can follow a topic, and are then emailed about it whatever
     its category's tick. Posting in a topic follows it. So before the site
     opens, set up a queue that keeps its jobs through a restart, such as
     Solid Queue: Rails' default forgets emails it hasn't sent.
   - New: one daily summary instead of an email for each post. To offer it,
     add `bin/rails radiant_forum:daily_summaries` to cron, once a day, then
     turn on `forum.daily_summaries?`.
   - Nothing posted before the migration is marked as new to anyone.
   - New: pictures can be pasted into posts. Add `bin/rails
     radiant_forum:tidy` to cron, once a day, to delete those never posted,
     and what moderators deleted more than 30 days ago.
   - New: moderators. Name some for each category, on its page in the admin,
     and set `forum.reports_to` for reports in categories with none. Reports
     are emailed, so need the queue above.
   - New: people can thank each other for posts, unless `forum.thanks?` is
     turned off.
   - iPhone photos: `bin/rails runner 'p RadiantForum::Photo.reads_heic?'`
     should say `true`. If not, install libheif's HEVC decoder (on Debian and
     Ubuntu, `libheif-plugin-libde265` or `libde265-0`) and restart.
   - **To decide:** photos already in the forum may say where they were
     taken. New ones don't, unless `forum.attachment.keep_location?` is on.
     To clean the old ones, after bringing in the files, run
     `rake radiant_forum:clean_photos`. It can't be undone, so keep the old
     server's folder.
   - Leave out the site's own `forums/show.html.haml`: the gem now shows a
     category's description that way itself.
9. Assets and limited files. First the pictures and files in Assets (gem
   `radiant_clipped`), after the import (step 2), as it goes by the `assets`
   table:
   - Copy the old server's asset files to a private place, not the new
     site's `public`, keeping the folders `system/assets/<number>/original`.
     The old `paperclip.path` setting says where they are: normally
     `public/system/assets`, which Capistrano links to `shared/system`. Also
     check `shared/public/assets`.
   - Copy and run the gem's migrations, then run
     `rake "radiant_clipped:import_files[/path/to/copy]"`, naming the folder
     that has `system` in it. It only reads the copy, and can be run again.
   - Look at the files it lists as missing, and open some pages with pictures.
     Files keep their addresses, so links in pages and emails still work.
   - Keep the copy until the new site has been checked and backed up.

   Then limited files (gem `radiant_downloads`, after the assets and reader
   gems). The old site's downloads become assets:
   - Count the rows of the old `downloads` table. If there are none, just
     copy and run the gem's migration.
   - Otherwise keep that table, and the `permissions` rows whose
     `permitted_type` is "Download". Copy the old server's
     `secure_downloads` folder to a private place, not `public`, and run
     `rake "radiant_downloads:import_files[/path/to/secure_downloads]"`.
     Look at the files it lists as missing. Old `/downloads/12` addresses
     and the `r:download` tags keep working.
   - The old nginx rule for `/secure_downloads/` isn't needed.
   - New: whoever uploads a file can limit it to groups. It's open to anyone
     unless they do, on a group's own pages too.
10. The marketplace (gem `radiant_marketplace`, after the reader gem):
    - Copy and run its migration. The old `adverts` table and its rows stay.
    - Copy the old server's `public/attachments/images` folder across and
      run `rake "radiant_marketplace:import_pictures[/path/to/images]"`.
      Look at the pictures it lists as missing.
    - The old site let two groups advertise, `stnz.fft_marketplace_group_id`
      and `stnz.st_group_id`: put both ids in `marketplace.member_group_ids`,
      separated by a comma. No current subscription is asked for, as before.
    - In cron, `radiant:extensions:marketplace:email_warnings` becomes
      `radiant_marketplace:email_warnings`, once a day. Its links need
      `site.host`, and the sender is `email.address`.
    - Pages with their own script for the old marketplace's select boxes or
      search no longer need it.

11. The conference (gem `radiant_conference`, after the membership manager).
    New for STNZ (Dean, 23 December 2026). The old database does have a
    `conference_subscriptions` table: count its rows, and check the gem's
    migration runs with it there.
    - Copy and run its migration, which makes its tables.
    - Make a reader group for the conference, at the top with no parent,
      with the full price. Below it, a group for each day, and below each
      day its options, such as field trips and dinners, with their prices.
    - Make the conference page, the group's home page, with the registrars'
      reader ids in its `registrar_access_reader_ids` field.
    - Set the `conference.*` settings in `settings.yml`, with the group's id
      in `conference.root_group_id`. Blank it between conferences.
    - Invoices show `membership.tax_number` unless the conference has a
      number of its own, and no tax number if both are blank.
    - Try a registration paid online, and one by cheque, before opening it.
12. Membership tags and the yearly reminder:
    - Branch admins are now group admins. Run `group_admin.sql`, one line at
      a time, on the new site only, then check 16 again: it should find
      nothing but pages 1537 and 5656, until part 5. Sign in as a group admin
      who isn't the secretary and open their group's page. `/branch_admin/`
      addresses still work and go to `/group_admin/`.
    - In cron, with Xero, `radiant:extensions:nzffa:synchronize_xero_payments`
      (Sundays, 7:02) becomes `radiant_xero:sync_payments`.
    - In cron, `radiant:extensions:nzffa:subscription_email_warnings` (14
      November) becomes `radiant_membership_manager:renewal_reminders:send`.
      Run `...:list` first to see who would get it. The old
      one called the organisation NZFFA; the new one uses
      `membership.short_name`.
    - `r:config:setting` (settings) and the ReaderPage type have no Rails 8
      version. Check 15 shows whether
      the site uses them.
13. Snippets, stylesheets and page extras. All keep their old tables and
    columns, so the content is there as soon as the gems are; copy and run
    the migrations of those that have them.
    - `radiant_snippets`: nothing else to do.
    - `radiant_sheets`: check 13 lists the stylesheets and scripts that use
      a filter. Sass and SCSS need the `sass-embedded` gem in the site's
      Gemfile, and any Compass mixins replaced, as Compass is gone. Put the
      compiled JavaScript in place of any CoffeeScript.
    - `radiant_page_parts`, then `radiant_relations`, which needs it. Look
      at the pages from check 14 that use `r:related_pages` with `order`:
      the pages are now sorted, where the old site ignored the order.
    - `radiant_scheduler`: pages keep their "Appears on" and "Expires on"
      dates.
    - The tags of the old grandchildren, date, id and find-by-id
      extensions are in Radiant itself now, so those gems go.
      `r:find id="..."` now shows published pages only.
    - `radiant_navigation_tags` (`r:nav`) and `radiant_html_tags` (`r:h1`,
      `r:ul` and the like). With both, `r:nav` is the menu, as before.
    - `radiant_direct_link`: leave `dev.host` blank until the site has a dev
      address, then set it. Unpublished pages are plain text without one, and
      link there with one. It's called Page Finder in the admin now, and has a
      box above the page list for finding a page.
    - Group admins can't add or change Radius tags on their pages
      (`radiant_page_reader_group_permissions`). Tags already in a page stay,
      and only an administrator or designer can change them. Move what a
      group's pages need into the layout, or into a part of a page above
      that the layout shows with `r:content part="..." inherit="true"`.

14. From the trial with STNZ's pages, 23 December 2026 (902 published pages;
    899 rendered, and the other three expired in 2009):
    - `r:cache` is in the layouts `main` and `fft_main`, so the site needs
      `radiant_fragment_cacher`. If it runs as more than one process, its
      cache store must be one they share.
    - A ReaderPage (9029) has a type with no Rails 8 version. With Radiant's
      fix for uninstalled types it shows as an ordinary page. Without it the
      page tree and unknown addresses fail, so check the fix is in first.
    - The two SearchPage pages (2145, 2146) and `r:search`, on them and on pages
      1816 and 2921, need `radiant_search`, which step 16 sets up.
    - `r:find id="..."` no longer shows drafts. Page 8674, the poplar trials'
      front page, was one, and pages 8679, 8680 and 8699 take their heading
      and menu from it. It's published on the live site since 23 December
      2026, so check a fresh copy of the database has it published.
    - Page 8674 is limited to the Committee group (205) on the live site, so
      its 42 published pages, public until the move, are for the committee
      only after it. Tried on a copy: a visitor is sent to sign in, and a
      member outside the committee is refused. Check it again after the move.
    - The officer tags on page 1285, and in newsletters 4391 and 4700, stay.
      They show the readers whose ids are in that page's fields
      (`secretary_reader_id`, `president_reader_id`, `treasurer_reader_id`,
      `councillor_reader_id`, `newsletter_editor_reader_id`), as the home page
      of groups 229 and 515. Check the fields come across, with their names in
      small letters, and that the page shows each officer.
    - Pages inherit their groups from the pages above, so pages under Members
      (1284) are members-only only if Members, or a page between, has a group.
      Members itself has none; Membership (1285) does. Settle whether the
      newsletters under Members should be members-only.
    - `/css/2016-nzffa.css` is built from five other stylesheets with
      `r:find id="..."`, which needs Radiant's fix for finding stylesheets
      by id. Without it the site loses its styling.
    - The pages under Species (1088), and 42 other sets, share positions.
      Radiant's migration numbers them by title; put them in order after.
    - Dates now show New Zealand's day. The old site showed some a day early.
    - Names of layouts and snippets differ in case ("FFT_main", "fft_main").
      That works on MySQL and MariaDB, but not on SQLite or PostgreSQL.
15. The new look, agreed with Dean on a copy of the site, 26 December 2026. It
    changes the new site's database only. Do it before steps 16 and 17, which
    edit the same layouts and snippets.
    - It gives Headlines a tab under the green bar, open on the home page and
      closed elsewhere. Lists of links and the marketplace's choices become
      tiles, and adverts, forms and boxes get new styles. It also takes out
      layouts, snippets, scripts and stylesheets that nothing used, and the old
      Google Analytics code, which stopped collecting in 2023.
    - Back up the database. Run `bin/rails runner cutover/new_look/apply.rb` to
      see what it would do, then again with `APPLY=1` in front to do it. It does
      everything or nothing.
    - It stops if a stylesheet, layout or snippet it replaces or removes has
      changed on the live site since the copy of 23 December 2026, or if a page
      has begun to use something it removes. Bring the change into the files in
      `new_look/` first, then update the fingerprint in `apply.rb`.
    - Browsers keep a stylesheet for 30 days, so the site's stylesheet moves from
      `/css/2016-nzffa.css` to `/css/stnz-2026.css`. After a later change to the
      styles, visitors may see the old ones for up to 30 days unless the address
      changes again.
    - The wood behind Headlines is asset 1869 (`PICT1817-bg2.jpg`). Check it came
      across, and that `/system/assets/1869/PICT1817-bg2.jpg` opens.
    - Look at the home page, Timber species, Timber grades, the marketplace and an
      advert, on a computer and a phone. Timber grades has the edit Dean made on
      the live site on 26 December, which turns its links into tiles.
    - Sign in as a member and look at the company listing, a new advert, My
      adverts, the account pages and the members page, and as a group admin at a
      group's members and messages. They were tried with a made-up member, but
      not with a subscription, an invoice, or topics in the forum.
    - The samples on the trial copy (a company and its adverts) aren't part of it.
16. The site's own search, `radiant_search`, in place of Google's and the old
    `radiant-search-extension`. Tried on a copy of the site, 30 December 2026.
    It changes the new site's database only.
    - Copy and run its migration. The old gem goes.
    - Back up the database. Run `bin/rails runner cutover/search.rb` to see what
      it would do, then again with `APPLY=1` in front to do it. It does
      everything or nothing, and gets every page's words ready to search.
    - It puts the site's own box where Google's is: in the layout `main`, and for
      the technical reports on pages 5902, 5799 and 5904. Those three search only
      the technical reports.
    - The newsletter search (page 2921) kept to `/participate/...`, an address the
      newsletters have moved from. It now keeps to the address page 2921 has, and
      its old results page (2146) becomes a draft.
    - The search of blogs on page 1816 is inside `r:hide`, so it isn't shown. Leave
      it, or take it out by hand.
    - Check Admin Help's group (1825) came across: signed out, `/admin-help/` and
      the pages below it should ask for a sign-in, and a search shouldn't find
      them.
    - If pages are brought in afterwards, run `bin/rails radiant_search:fill`.
    - Try a search signed out, then signed in as a member, on a computer and a
      phone. Try the box on the newsletters and on the technical reports.
    - Once the new site has settled, delete the two searches in Google's
      Programmable Search Engine.
17. Spans and comments round Radius tags. They kept CKEditor 4 from changing the
    tags, and CKEditor 5 doesn't need them. Do this before anybody edits pages
    on the new site, and after steps 15 and 16.
    - Back up the database. Run `bin/rails runner cutover/radius_tags.rb` to see
      what it would do, then again with `APPLY=1` in front to do it. It does
      everything or nothing, and only on pages: not layouts or snippets.
    - It leaves a comment that hides more than an opening or closing tag, and
      lists it.
    - Tried on a copy, 31 December 2026: 453 spans and 202 comments on 184 pages.
      Every page was compared before and after, and visitors see the same but on
      two: page 9014 loses a stray `-->`, and the test page 3864 shows an error
      that a comment hid.
    - The comment on page 5937 stays. It shows editors how to put a span round a
      tag, which they needn't do now.
18. Tags under their old names. They still work, so this can wait until the site
    has settled, but do it before a Radiant release drops them. Check 17
    lists where they are.
    On STNZ's pages, 24 December 2026:
    - Counted before step 15, which removes some of these layouts and snippets,
      and step 16, which replaces pages 2145 and 2146's text.
    - `r:url`, 669 uses: on 162 pages, 16 of them drafts; in the layouts `main` and
      `fft_main`; and in the snippets `adverts-menu`, `breadcrumbz`,
      `corresponding-tg`, `cssmenu`, `cssmenu2`, `cssmenu_nzffa` and
      `library-menu`.
    - Page 5915 has it inside `r:assets:each`, so change that one by hand first.
    - `r:assets:link`: page 2029, twice.
    - None of the other old names.
    - Change them with Find/Replace, under Content in the admin, after a
      backup, as it has no undo. Then run check 17 again.

      | Old name | Use instead |
      |---|---|
      | `r:url` | `r:path` |
      | `r:if_url`, `r:unless_url` | `r:if_path`, `r:unless_path` |
      | `r:navigation urls="..."`, and `r:url` in it | `paths="..."`, `r:path` |
      | `r:comment` | `r:hide` (with the forum, `r:comment` shows a comment) |
      | `r:meta`, `r:rfc1123_date` | `r:field`, `r:date format="rfc1123"` |
      | `r:assets:link`, `r:assets:image` and the like | `r:asset:link`, `r:asset:image` |
      | `r:truncate`, `r:recipient:edit_url` | `r:truncated`, `r:recipient:edit_preferences_url` |
      | `r:tbdoy` | `r:tbody` |

    - Inside `r:assets:each`, `r:url` is the file's address, not the page's.
      Change it to `r:asset:url` there: `r:path` would link to the page.
      Leave `r:assets:each` itself, which isn't an old name.
    - `r:navigation` with `urls` needs Radiant's fix for it (radiant/radiant#515).
    - `lib/tasks/pests.rake`, which imported the pest pages in 2009, uses
      `Page.find_by_url`, which fails on Rails 8. Leave it out of the new site.

19. Links with the site's own full address, such as `https://www.specialtytimbers.nz/adverts/`.
    They're better as `/adverts/`, which still works if the site moves to another
    address. They work as they are, so this can wait until the site has settled.
    - Run `bin/rails runner cutover/own_links.rb`. It lists them by page, snippet
      and layout, newsletters apart. It changes nothing.
    - On STNZ's pages, 1 January 2027: 8 on 6 pages, 15 in 5 newsletters or their
      template, and none in snippets or layouts.
    - Shorten those in pages: click the link in the editor, open its form and
      press Update, and the editor takes the address off. Change a picture's, or
      a link in a page that isn't in CKEditor, in its code. Files and forum
      topics keep their addresses in the move, so links to them can be shortened
      too.
    - Leave the full address in a newsletter that's still emailed from its page,
      as a short link leads nowhere in an email.

## 4. After cutover

- With `radiant_xero`, the office signs in to Xero once from the Xero admin
  page, and STNZ's bank accounts are mapped for the payment sync
  (`membership.xero.payment_methods`).
- Members sign in again: old sessions and remember-me cookies don't carry
  over.
- Reword messages and pages that mention Gravatar (check 11).
- Check the layouts from check 10: inside a nested layout, `r:layout`,
  `r:if_layout` and `r:unless_layout` now name the page's own layout. Haml layouts and parts aren't supported yet.
- Files attached to posts in a forum with groups need signing in. Look at
  the pages and messages from check 12, which use such files.
- Pages using `r:forum:topics:latest`, `r:forum:topics:each` or
  `r:forum:posts:each` (check 12) list public forums' topics only. If
  `forum.public?` is off, they show nothing.
- Two-step login. A week or two after the move:
  - Two administrators set it up first, under Settings, Personal, and keep their
    recovery codes. Then neither can be locked out for good.
  - In Settings, Two-step login, set "Who has to use it" to "Administrators".
    Leave browsers remembered for 30 days. Group admins can choose to use it.
  - Tell the other administrators before that. They need an authenticator app on
    their phone, and are taken through setting it up when they next log in.
    Ask each to do it that week: until then, their password alone is enough.
  - Users with no email address aren't told when it's turned on or off for them.
    Check that each administrator has one.
  - If nobody can get in, the server's administrator can run
    `bin/rails "radiant_two_step:off[login]"`, with the person's login.

## 5. Last: rewrite the admin help pages

The help pages under Admin Help describe the old site, so rewrite them once
everything above is settled. The membership manager's manual
(`docs/manual.md` in its repository) explains the rules and can be linked to
or copied from.

- **Pages to rewrite** (STNZ, from the copy of 23 December 2026):
  - Members: 2833 Member Management, and below it 1826 Special Cases and Role
    types, 2499 Branch secretary roles, 6251 Updating branch officers, 6256
    Subscription renewal reminders, 8230 Annual Rake Task, 8333 Create a
    Branch or Action Group. Also 1537 Group_admin dashboard, 7764 Adjusting
    levies & fees, 7765 Updating Branch Officers and 7639 Xero Tab. 6251 and
    7765 look like the same subject: keep one.
  - Newsletters: 2854 Creating a new newsletter, 2855 Sending newsletter,
    2852 Publishing branch newsletters, 4003 Newsletter and those below it.
  - Pages and tags: 2834 HTML and useful code, 2366 Radius tags and those
    below it, 3136 Using CK editor, 3137 CK editor and images. Leave out
    putting a span or a comment round a tag, as on 5937: it isn't needed.
  - Conference: 2862, 2863, 5655, 5656 and 2944.
- **Decide whether STNZ needs them:** many were written for NZFFA (branches,
  action groups, the levy, the Tree Grower) and came with its site. So did the
  test pages under 6346 and 6435.
- **Changed most:** group admins (was branch admins) and officer roles,
  friends, newsletters written by group admins from a page, the unsubscribe
  link, conference setup, levies and fees in Settings, the Xero page, renewal
  reminders, CKEditor 5, and tags (Available Tags in the page editor).
- **Pictures** show the old admin screens, so they need taking again.
- **Leave out** what's gone, such as the old rake tasks' names. The search tags
  are in `radiant_search`'s manual.
- Links to a help page break if its address changes: keep the address, or
  redirect it.
