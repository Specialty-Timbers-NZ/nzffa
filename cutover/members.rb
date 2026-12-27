# Specialty Timbers NZ's members and registered readers, agreed with Dean on
# 26 December 2026. Run it on the new site only, once settings.yml, groups.yml
# and levels.yml are in place.
#
#   bin/rails runner cutover/members.rb            shows the counts, changes nothing
#   APPLY=1 bin/rails runner cutover/members.rb    does it
#
# It does everything or nothing, and sends no emails. It shows counts, not
# members' details.
class StnzMembers
  include RadiantMembershipManager

  MEMBERS, NEWSLETTER, UNSUBSCRIBED, MARKETPLACE = 515, 230, 519, 229
  # Lists the office kept of people joining, all outside the members group.
  JOINING_LISTS = [517, 518, 520, 521, 522, 523, 525].freeze
  # The day the registration form began to add people to the newsletter
  # group. Check it against the registrations by day, which this shows.
  OPENED = Time.find_zone!("Auckland").local(2025, 7, 14)
  APPLICATION_PAGE = 9034
  REGISTRATION_PAGE = 1454

  def self.run(apply:)
    ActiveRecord::Base.transaction do
      new.run
      puts apply ? "Done." : "Nothing changed. Run it with APPLY=1 to do this."
      raise ActiveRecord::Rollback unless apply
    end
  ensure
    # Radiant keeps its settings in the cache, which isn't undone with the rest.
    Radiant::Config.initialize_cache
    Rails.cache.clear if apply
  end

  def run
    check
    find_registered # before the inherited subscriptions go
    leave_out_inherited
    subscribe_members
    fill_registered
    application_page
    registration_words
    account_emails
  end

  private

  def say(text) = puts("- #{text}")
  def readers = RadiantReader::Reader
  def groups = RadiantReader::Group
  def organisation = RadiantMembershipManager.organisation
  def in_groups(*ids) = RadiantReader::Membership.where(group_id: ids.flatten.compact).distinct.pluck(:reader_id)

  def check
    abort "The Registered group is already set, so this has been done." if organisation.non_members_group_id
    abort "Make the settings first: the members group should be #{MEMBERS} and the newsletter group #{NEWSLETTER}." unless
      organisation.members_group_id == MEMBERS && organisation.newsletter_group_id == NEWSLETTER
    abort "Take subscription payments should be off." if organisation.take_payments?
    levels = LevelRecord.where(active: true)
    abort "There should be one level, at $0, and no add-ons (levels.yml)." unless levels.count == 1 && levels.first.annual_price.to_d.zero?
    abort "Some subscriptions have a level already, so they were made on this site. Look at them first." if Subscription.where.not(level: [nil, ""]).exists?
    say "readers: #{readers.count}, of whom #{readers.where(activated_at: nil).count} haven't confirmed their email address"
    say "members (group #{MEMBERS}): #{in_groups(MEMBERS).size}"
  end

  def find_registered
    since = readers.where(created_at: OPENED..)
    say "registered since #{OPENED.to_date}: #{since.count}, of whom #{since.where(activated_at: nil).count} haven't confirmed"
    days = readers.where(created_at: (OPENED - 6.weeks)..(OPENED + 2.weeks)).pluck(:created_at).map { _1.in_time_zone("Auckland").to_date }.tally.sort
    say "registrations by day around then: #{days.map { |day, count| "#{day} #{count}" }.join(", ").presence || "none"}"

    been_members = in_groups(MEMBERS, organisation.past_members_group_id, organisation.non_renewed_members_group_id) | Subscription.distinct.pluck(:reader_id)
    left = { "not in the newsletter group" => since.ids - in_groups(NEWSLETTER),
             "not confirmed" => since.where(activated_at: nil).ids,
             "a member, or has been one" => since.ids & been_members,
             "resigned" => since.ids & in_groups(organisation.resigned_group_id),
             "unsubscribed from the newsletter" => since.ids & in_groups(UNSUBSCRIBED),
             "in the marketplace group or a list of people joining, but not a member" => (since.ids & in_groups(MARKETPLACE, JOINING_LISTS)) - been_members }
    left.each { |why, ids| say "  left out, #{why}: #{ids.size}" }
    @registered = since.ids - left.values.flatten
  end

  # They're NZFFA's. Left in, the Re-apply button would take everyone in
  # them for a past member of Specialty Timbers.
  def leave_out_inherited
    { "subscriptions" => Subscription, "orders" => Order }.each do |name, model|
      years = model.pluck(:created_at).compact.map(&:year).tally.sort.map { |year, count| "#{year} #{count}" }
      say "inherited #{name} left out: #{model.count}#{" (by year: #{years.join(", ")})" if years.any?}"
    end
    [*(RadiantXero::OrderSync if defined?(RadiantXero)), OrderLine, Order, GroupSubscription, Subscription].each(&:delete_all)
  end

  def subscribe_members
    ids = in_groups(MEMBERS)
    resigned = ids & in_groups(organisation.past_members_group_id, organisation.non_renewed_members_group_id, organisation.resigned_group_id)
    say "members who are also in the past members, non-renewed or resigned group, which they come out of: #{resigned.size}"
    lost = Hash.new(0)
    ending = readers.where(id: ids).map do |reader|
      before = reader.group_ids
      subscription = Enrolment.new(reader).join
      abort "The order for reader #{reader.id} isn't $0 and paid. Nothing was changed." unless subscription.order.paid? && subscription.order.amount.zero?
      (before - reader.reload.group_ids).each { lost[_1] += 1 }
      abort "Reader #{reader.id} isn't in the members group. Nothing was changed." unless reader.group_ids.include?(MEMBERS)
      subscription.expires_on
    end
    say "$0 subscriptions made: #{ending.size}#{", to #{ending.uniq.join(", ")}" if ending.any?}"
    say "  groups they came out of: #{lost.map { |id, count| "#{id} (#{count})" }.join(", ")}" if lost.any?
  end

  def fill_registered
    group = groups.create!(name: "Registered", public: false)
    Radiant::Config["membership.non_members_group_id"] = group.id.to_s
    @registered.each { |id| RadiantReader::Membership.create!(group_id: group.id, reader_id: id) }
    say "Registered group made (#{group.id}), with #{group.memberships.count} readers"
    say "newsletter group: #{in_groups(NEWSLETTER).size} readers, as before"
  end

  # The page had the old application form and the rules. The form is the
  # membership manager's now, so the page keeps the rules, which people
  # joining agree to (membership.rules_path).
  def application_page
    part = Page.find(APPLICATION_PAGE).parts.find_by!(name: "body")
    text = part.content.gsub("\r\n", "\n")
    form = %r{<p><r:mailer:form>.*?</r:mailer:form>}m
    abort "Page #{APPLICATION_PAGE} has no application form to replace. Look at it first." unless text.scan(form).one?
    part.update!(content: text.sub(form, <<~HTML.strip))
      <p>To apply, sign in and send us an application. Register first if you haven't yet: it's free.</p>
      <p><a href="/membership/join"><b>Apply for membership &raquo;</b></a></p>
    HTML
    say "page #{APPLICATION_PAGE}: a link to the new application form in place of the old form, above the rules"
  end

  # Shown beside the registration form, where the newsletter is a box to tick.
  def registration_words
    part = Page.find(REGISTRATION_PAGE).parts.find_by(name: "register")
    old = "you will receive our FREE regular newsletter"
    unless part&.content.to_s.include?(old)
      return say("page #{REGISTRATION_PAGE}: its \"register\" part no longer says \"#{old}\", so it's left as it is")
    end

    part.update!(content: part.content.sub(old, old.sub("will", "can")))
    say "page #{REGISTRATION_PAGE}: \"you can receive\" the newsletter, not \"will\""
  end

  # The line with a password is for people someone else registered.
  def account_emails
    line = %r{<li>password: <strong><r:recipient:password />\s*</strong></li>}
    messages = %w[welcome activation invitation].filter_map { RadiantReader::Message.functional(_1) }
    messages.select { _1.body.match?(line) && !_1.body.include?("if_clear_password") }.each do |message|
      message.update!(body: message.body.sub(line) { "<r:recipient:if_clear_password>#{$&}</r:recipient:if_clear_password>" })
      say "email \"#{message.subject}\": the password line shows only when there's one to show"
    end
    layout = Layout.find_by(name: "Newsletter")
    return unless layout&.content&.include?("NZFFA Newsletter")

    layout.update!(content: layout.content.sub("NZFFA Newsletter", "Specialty Timbers NZ"))
    say "layout Newsletter, which emails use: its title is Specialty Timbers NZ, not NZFFA Newsletter"
  end
end

StnzMembers.run(apply: ENV["APPLY"] == "1")
