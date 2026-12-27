# Specialty Timbers NZ's new look, and a tidy-up of its layouts, snippets and
# stylesheets. Tried on a copy of the site's pages, December 2026.
#
#   bin/rails runner cutover/new_look/apply.rb            shows what it would do
#   APPLY=1 bin/rails runner cutover/new_look/apply.rb    does it
#
# It does everything or nothing. It stops if a stylesheet or snippet it replaces
# has changed since the new one was made from it, or if something it removes is in
# use: look at the change, and bring it into the new file, before going on.
require "digest"

class NewLook
  HERE = __dir__
  MAIN_SHEET = 2988 # built from the others with r:find
  CSS_FOLDER = 1447
  # Browsers keep a stylesheet for 30 days, so the new one needs a new address.
  OLD_ADDRESS, NEW_ADDRESS = "2016-nzffa.css", "stnz-2026.css"
  # Page id => the new file, and the start of the SHA-256 of the text it was made from
  SHEETS = { 2985 => ["2016-reset.css", "ac5a448688ef3182"], 2983 => ["menu.css", "2654b742065c2325"],
             3000 => ["submenu.css", "cc85d9803492c08a"], 2987 => ["2016-style.css", "378f14e41c8e7449"] }.freeze
  CHOICES = "c63bd48a5a7d2023" # the marketplace's choices, in the snippet "adverts"
  LAYOUTS = { 18 => "dbdd4f9f5690779e", 25 => "77889bf2508c6c80", 49 => "b81a6a62c70aaf66", 64 => "5cdaa3a89f0eb7a9", 67 => "c1cd3bf018628736", 76 => "3bee4f0f43d7d8ac", 77 => "fbf73296fffe3bef" }.freeze
  SNIPPETS = %w[cssmenu cssmenu-fft cssmenu_nzffa library-menu h4title secretary tg author_article articles
                newsletter corresponding-tg].freeze
  # Stylesheets and scripts nothing uses: good_form.css, jquery.tristate.min.js, isotope, isotope.js
  PAGES = { 1448 => "good_form.css", 2295 => "jquery.tristate.min.js", 6360 => "isotope", 6361 => "isotope.js" }.freeze
  # Pages with a call to a snippet that no longer exists
  MISSING = { 29 => "advert_nzffa", 304 => "advert_aon", 9014 => "advert_treefarmer" }.freeze

  def self.run(apply:)
    ActiveRecord::Base.transaction do
      new.run
      puts apply ? "Done." : "Nothing changed. Run it with APPLY=1 to do this."
      raise ActiveRecord::Rollback unless apply
    end
    Rails.cache.clear if apply
  end

  def run
    abort "The new look is already here." if Page.exists?(slug: NEW_ADDRESS)
    stylesheets
    headlines
    main_layout
    nested_layouts
    marketplace
    account_pages
    forum_messages
    missing_snippets
    remove
    check
  end

  private

  def say(text) = puts("- #{text}")
  def tidy(text) = text.to_s.gsub("\r\n", "\n")
  def file(name) = File.read(File.join(HERE, name))
  def sheet(id) = Page.find(id).parts.find_by!(name: "body")
  def digest(text) = Digest::SHA256.hexdigest(tidy(text).strip)[0, 16]

  def unchanged!(what, text, expected)
    abort "#{what} has changed since the new look was made. Nothing was changed." unless digest(text) == expected
  end

  # Edits a text, stopping if what's to be changed isn't there.
  def edit(what, text, changes)
    changes.reduce(tidy(text)) do |result, (pattern, replacement)|
      result.sub(pattern) { replacement.respond_to?(:call) ? replacement.call($&) : replacement }
            .tap { abort "#{what}: couldn't find #{pattern.inspect}. Nothing was changed." if result !~ (pattern.is_a?(String) ? /#{Regexp.escape(pattern)}/ : pattern) }
    end
  end

  def stylesheets
    SHEETS.each do |id, (name, was)|
      unchanged!("Stylesheet #{id} (#{name})", sheet(id).content, was)
      sheet(id).update!(content: file(name))
    end
    page = StylesheetPage.create!(slug: "page-styles.css", title: "page-styles.css", breadcrumb: "page-styles.css",
                                  parent_id: CSS_FOLDER, status_id: 100)
    page.parts.find_or_initialize_by(name: "body").update!(content: file("page-styles.css"))
    main = edit("Stylesheet #{MAIN_SHEET}", sheet(MAIN_SHEET).content, %r{<r:find id="6360"><r:content /></r:find>(\n|\z)} => "")
    sheet(MAIN_SHEET).update!(content: "#{main.rstrip}\n<r:find id=\"#{page.id}\"><r:content /></r:find>\n")
    Page.find(MAIN_SHEET).update!(slug: NEW_ADDRESS, title: NEW_ADDRESS, breadcrumb: NEW_ADDRESS)
    say "stylesheets: four shorter, page-styles.css added, all served from /css/#{NEW_ADDRESS}"
  end

  def headlines
    Snippet.find_or_initialize_by(name: "headlines").update!(content: file("headlines.html"))
    say "snippet headlines: the tab and its panel"
  end

  def main_layout
    layout = Layout.find(79)
    text = edit("Layout main", layout.content,
                %r{<h3><r:snippet name="breadcrumbz"/></h3>\n      </div>\n} => ->(found) { "#{found}<r:snippet name=\"headlines\"/>\n" },
                %r{    <r:cache name="fft-headlines".*?</r:cache>\n}m => "",
                %r{  <script type="text/javascript">\n    \$\(window\)\.load\(function\(\) \{\n      \$\("#headlines"\).*?</script>\n}m => "",
                %r{<r:if_path matches="adverts"><r:snippet name="adverts-menu"/></r:if_path>\n} => "",
                %r{  <script src="/javascripts/select2.js"></script>\n} => "",
                %r{  <script>\n  function myFunction\(\) \{\n.*?</script>\n}m => "",
                %r{<script type="text/javascript">\n    var gaJsHost.*?_trackPageview\(\);\n  </script>\n}m => "",
                %r{<script>\n\$\(function\(\) \{\n    \$\('a\.pop'\)\.hover.*?</script>\n}m => "")
    layout.update!(content: text)
    say "layout main: headlines tab; old Google Analytics and unused scripts gone"
  end

  def nested_layouts
    Layout.where(id: [24, 30, 62, 65]).each do |layout|
      layout.update!(content: edit("Layout #{layout.name}", layout.content,
                                   /<r:inside_layout name="fft_main"/i => '<r:inside_layout name="main"'))
    end
    plain = Layout.find(70)
    plain.update!(content: edit("Layout #{plain.name}", plain.content,
                                %r{  <script src="/js/jquery.tristate.min.js"></script>\n} => "",
                                %r{  <script src="https://awesome-table.com/AwesomeTableInclude.js"></script>\n} => ""))
    say "layouts #{Layout.where(id: [24, 30, 62, 65]).pluck(:name).join(", ")} go inside main, instead of fft_main"
  end

  def marketplace
    choices = Snippet.find_by!(name: "adverts")
    unchanged!("Snippet adverts", choices.content, CHOICES)
    choices.update!(content: file("marketplace_choices.html"))

    # The marketplace names its own pages now, so there the crumbs come from
    # the snippet's own lines. The layout sees only the last part of these
    # addresses: /12-title/ for an advert, /my_adverts/ and /new/ for a
    # member's pages. Other pages end in /new/ and /edit/ too, so those two go
    # by the marketplace's layout.
    crumbs = '<r:breadcrumbs separator="&raquo;&nbsp;"/>'
    link = '<a href="/adverts/">Marketplace</a>'
    member = %(<r:find id="1"><a href="<r:path/>"><r:breadcrumb/></a></r:find>&raquo; #{link}&raquo; <r:title/>)
    trail = Snippet.find_by!(name: "breadcrumbz")
    trail.update!(content: edit("Snippet breadcrumbz", trail.content,
                                crumbs => %(<r:unless_path matches="^/(adverts|\\d+-|my_adverts|edit_company_listing|(register|subscriptions|renew|join|new|edit)/?$)">#{crumbs}</r:unless_path>),
                                link => "#{link}&raquo; #{crumbs}",
                                '<r:if_path matches="adverts">' => '<r:if_path matches="^/adverts">',
                                "&raquo; Registration" => "&raquo; <r:title/>",
                                '"^/(details|subscriptions|update|renew)/$"' => '"^/(subscriptions|renew)/?$"',
                                '<r:if_path matches="become-a-member">' => lambda { |_found|
                                  %(<r:if_path matches="^/(my_adverts|edit_company_listing)">#{member}</r:if_path>\n) +
                                    %(<r:if_path matches="^/(new|edit)/?$"><r:if_layout name="^fft$">#{member}</r:if_layout>) +
                                    %(<r:unless_layout name="^fft$">#{crumbs}</r:unless_layout></r:if_path>\n<r:if_path matches="^/(register|join)/?$">)
                                }))
    frame = '<r:if_path matches="^/adverts/?$"><div class="marketplace"></r:if_path>' \
            '<r:if_path matches="^/(adverts/)?\d+-"><div class="marketplace one"></r:if_path>' \
            '<r:content_for_layout/>' \
            '<r:if_path matches="^/(adverts/?$|(adverts/)?\d+-)"></div></r:if_path>'
    layout = Layout.find(62)
    layout.update!(content: edit("Layout #{layout.name}", layout.content, "<r:content_for_layout/>" => frame))
    say "marketplace: choices as tiles, a frame for its styles, and its breadcrumbs"
  end

  # These pages give a title, but have no heading of their own. The layout's
  # words about joining go, as the account page says how to join, or where an
  # application has got to. Messages such as "Your details have been saved"
  # weren't shown on any of these pages, as the layout left them out.
  def account_pages
    layout = Layout.find(36)
    heading = '<r:if_path matches="^/(register|account|reader_activation|login|preferences|edit_profile|directory|profile)/?$"><h2><r:title/></h2></r:if_path>'
    layout.update!(content: edit("Layout #{layout.name}", layout.content, %r{^(?=.*<r:content_for_layout/>)} => "#{heading}\n<r:content part=\"signals\"/>\n",
                                '"/become-a-member/"' => '"^/register/?$"',
                                # In the "Registration page words" setting now (settings.yml).
                                '<r:content part="register"/>' => "",
                                %r{^<r:if_path matches="\^/\(details\|subscriptions\|update\|renew\)/\$">\n<h2>Account</h2>\n.*?</r:if_path>\n}m => ""))
    say "layout #{layout.name}: a heading on the account pages"
  end

  # The forum's layout had its messages hidden, such as the one that says a
  # reported post will be looked at.
  def forum_messages
    layout = Layout.find(43)
    layout.update!(content: edit("Layout #{layout.name}", layout.content,
                                %r{<r:hide><r:content part="signals" */></r:hide>} => '<r:content part="signals"/>'))
    say "layout #{layout.name}: the forum's messages show"
  end

  def missing_snippets
    MISSING.each do |id, name|
      call = %r{<r:hide><r:snippet name="#{name}"/></r:hide>|<r:snippet name="#{name}"/>\n?}
      PagePart.where(page_id: id).each do |part|
        part.update!(content: tidy(part.content).sub(call, "")) if tidy(part.content).match?(call)
      end
    end
    say "pages #{MISSING.keys.join(", ")}: no call to a snippet that's gone"
  end

  def remove
    LAYOUTS.each { |id, was| unchanged!("Layout #{id}", Layout.find(id).content, was) }
    say "layouts removed: #{Layout.where(id: LAYOUTS.keys).pluck(:name).join(", ")}"
    Layout.where(id: LAYOUTS.keys).each(&:destroy!)
    # These name layouts deleted years ago, so they use their parent's already.
    lost = Page.where.not(layout_id: nil).where.not(layout_id: Layout.pluck(:id) + LAYOUTS.keys).pluck(:id)
    @orphans = Page.where(layout_id: LAYOUTS.keys).pluck(:id)
    Page.where(id: lost).update_all(layout_id: nil)
    say "pages naming a layout that's long gone, now naming none: #{lost.join(", ")}"

    Snippet.where(name: SNIPPETS).each(&:destroy!)
    say "snippets removed: #{SNIPPETS.join(", ")}"
    PAGES.each do |id, slug|
      page = Page.find(id)
      abort "Page #{id} isn't #{slug}. Nothing was changed." unless page.slug == slug && page.children.none?
      page.destroy!
    end
    say "stylesheets and scripts removed: #{PAGES.values.join(", ")}"

    Layout.where("content LIKE ?", "%#{OLD_ADDRESS}%").each { _1.update!(content: _1.content.gsub(OLD_ADDRESS, NEW_ADDRESS)) }
  end

  # Nothing that's left may use what's been removed.
  def check
    texts = PagePart.pluck(:page_id, :content).map { |id, text| ["page #{id}", text] } +
            [Layout, Snippet].flat_map { |kind| kind.pluck(:name, :content).map { |name, text| ["#{kind.name.downcase} #{name}", text] } }
    layouts = ["ffm + title + subpages", "no ads + title", "fft_main", "iframe", "tag no nesting", "FGLT newsletter", "ffm no content_for_layout"]
    used = { "a removed snippet" => /<r:snippet\b[^>]*name=["'](#{Regexp.union(SNIPPETS).source})["']/i,
             "a removed layout" => /(inside_layout|if_layout|unless_layout)\b[^>]*name=["'](#{Regexp.union(layouts).source})["']/i,
             "a removed stylesheet or script" => /good_form\.css|jquery\.tristate|isotope\.js|id=["'](#{PAGES.keys.join("|")})["']/,
             "the old stylesheet's address" => /#{Regexp.escape(OLD_ADDRESS)}/ }
    problems = texts.flat_map { |where, text| used.filter_map { |what, pattern| "#{where} uses #{what}" if text.to_s.match?(pattern) } }
    problems += @orphans.map { "page #{_1} uses a removed layout" }
    names = layouts.map(&:downcase)
    problems += Radiant::Config.where("#{Radiant::Config.connection.quote_column_name("key")} LIKE ?", "%layout%")
                               .select { names.include?(_1[:value].to_s.downcase) }.map { "setting #{_1[:key]} names a removed layout" }
    abort "#{problems.join("\n")}\nNothing was changed." if problems.any?
    say "checked: nothing uses what was removed. Now #{Layout.count} layouts and #{Snippet.count} snippets"
  end
end

NewLook.run(apply: ENV["APPLY"] == "1")
