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
| `levels.yml` | business size levels, the admin levy and the marketplace levy |
| `groups.yml` | moves to the reader group tree |
| `checks.sql` | read-only checks on a copy of the old database |
| `check_settings.rb` | checks `settings.yml` against the membership manager's list of settings, and lists what's still to decide: `ruby -I path/to/Radiant-membership-manager-extension/lib cutover/check_settings.rb` |

Still to come, as the port gets there: the Rails 8 site app itself (once
Radiant settles how sites are made, radiant/radiant#466), and the import
task that reads the old database into the new tables (once the membership
manager's engine has them).

## 1. Before cutover

1. Take a copy of the old database and run `checks.sql` on the copy.
2. Settle every `decide:` in `settings.yml`, `levels.yml` and `groups.yml`
   with STNZ, using the check results. They include:
   - **Business details**: legal name, postal address, phone, GST number,
     logo, member number label.
   - **Admin levy accounts**: the old code had none that worked; STNZ must
     give its Xero accounts, or the levels aren't valid.
   - **Level descriptions**: who the small, medium and large business
     sizes are for.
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

- Install libvips for readers' photos (`apt install libvips42`, or
  `libvips42t64` on newer Ubuntu).
- The site's Gemfile includes `radiant_windcave` (the payment provider
  extension); `settings.yml` chooses it in `membership.payment_provider`.
- Choose where uploads live (`config/storage.yml`): local disk on one
  server, or a cloud service.
- Rails credentials (never in this repository):
  - `windcave:` REST API `username` and `api_key`
  - `xero:` the Xero app's client id and secret
  - `active_record_encryption:` keys for the Xero tokens
    (`bin/rails db:encryption:init`)

## 3. Cutover

1. Put the old site into maintenance and take the final database copy.
2. Run the import into the new site (task to come). It copies readers with
   `crypted_password` and `password_salt` unchanged: old passwords are
   checked and replaced with bcrypt at each reader's next sign-in, so send
   **no** password reset email. `business_size` becomes the level;
   `belongs_to_fft` becomes membership of the marketplace group.
   The membership manager's migration keeps the old tables and rows and
   adds generic columns; the import then fills them and removes the old
   ones:
   - readers: `nzffa_membership_id` → `membership_id`.
   - subscriptions: `business_size` → `level` (its value is the level's
     key); `belong_to_fft` → a `group_subscriptions` row for the
     marketplace group where it isn't there already. Then remove those
     columns, and `membership_type` and `term`.
   - groups: the marketplace group's `annual_levy` and `account_codes` → a
     `subscription_groups` row (levels.yml), then remove the two columns.
3. Apply `groups.yml` on the new site only.
4. Apply `settings.yml` and `levels.yml`.
5. Copy `locales/en.yml` here into the new site's `config/locales/` (the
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

## 4. After cutover

- The office signs in to Xero once from the Xero admin page.
- Map STNZ's bank accounts for the payment sync (`Xero::PaymentMethods`).
- Members sign in again: old sessions and remember-me cookies don't carry
  over.
- Reword messages and pages that mention Gravatar (check 11).
- Check the layouts from check 10: inside a nested layout, `r:layout`,
  `r:if_layout`, `r:unless_layout` and `r:body` now name the page's own
  layout. Haml layouts and parts aren't supported yet.
