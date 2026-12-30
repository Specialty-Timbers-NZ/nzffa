# Specialty Timbers NZ's own search, in place of Google's and the old extension's.
# Tried on a copy of the site's pages, 30 December 2026. Run it after the new look.
#
#   bin/rails runner cutover/search.rb            shows what it would do
#   APPLY=1 bin/rails runner cutover/search.rb    does it
#
# It does everything or nothing, and stops if what it replaces isn't there.
class NewSearch
  MAIN_LAYOUT = 79
  SEARCH_PAGE, NEWSLETTER_RESULTS, NEWSLETTERS = 2145, 2146, 2921
  REPORTS = 5902 # Technical reports, whose own Google search is on these pages:
  REPORT_PAGES = [5902, 5799, 5904].freeze
  GOOGLE = %r{<script async src="https://cse\.google\.com/cse\.js\?cx=\w+">\s*</script>\s*}

  def self.run(apply:)
    ActiveRecord::Base.transaction do
      new.run
      puts apply ? "Done." : "Nothing changed. Run it with APPLY=1 to do this."
      raise ActiveRecord::Rollback unless apply
    end
    return unless apply

    puts "#{RadiantSearch::Entry.fill} pages are ready to search."
    Rails.cache.clear
  end

  def run
    header
    search_page
    newsletters
    reports
    check
  end

  private

  def say(text) = puts("- #{text}")

  # below="/" keeps this one to the whole site, even on a page of one section's results.
  def header
    layout = Layout.find(MAIN_LAYOUT)
    layout.update!(content: edit("Layout #{layout.name}", layout.content,
                                 /#{GOOGLE}<div class="gcse-searchbox-only"><\/div>/,
                                 '<div class="site-search"><r:search:form below="/" placeholder="Search this site" /></div>'))
    say "layout #{layout.name}: the site's own search box, in place of Google's"
  end

  def search_page
    page = Page.find(SEARCH_PAGE)
    abort "Page #{SEARCH_PAGE} isn't the search page. Nothing was changed." unless page.is_a?(SearchPage) && page.path == "/search/"
    page.parts.find_by!(name: "body").update!(content: <<~HTML)
      <r:search:form />
      <r:search:initial><p>Type a word or two to look for. Put words in quotes to find them together.</p></r:search:initial>
      <r:search:empty><p>Nothing was found for <strong><r:search:query /></strong>.</p></r:search:empty>
      <r:search:results>
      <p>Pages found: <r:quantity /></p>
      <ul class="search-results">
      <r:each><li><h4><r:link /></h4><p><r:search:highlight length="300" /></p></li></r:each>
      </ul>
      <r:search:pages />
      </r:search:results>
      <p><r:search:sign_in /></p>
    HTML
    say "page #{page.id}, #{page.path}: pages of results, best first"
  end

  # The old results page kept to an address the newsletters have moved from.
  def newsletters
    path = Page.find(NEWSLETTERS).path
    change_part(NEWSLETTERS, %r{<div id="searchform"[^>]*>\s*<r:search:form\b[^>]*url="/search/newsletter-search-results/"[^>]*>.*?</r:search:form>\s*</div>}m,
                %(<div class="section-search"><r:search:form below="#{path}" submit="Search newsletters" /></div>))
    Page.find(NEWSLETTER_RESULTS).update!(status_id: Status[:draft].id)
    say "page #{NEWSLETTERS}: its search keeps to #{path}. Page #{NEWSLETTER_RESULTS}, its old results, is a draft"
  end

  def reports
    path = Page.find(REPORTS).path
    REPORT_PAGES.each { |id| change_part(id, /#{GOOGLE}/, "") }
    REPORT_PAGES.each { |id| change_part(id, '<div class="gcse-search"></div>', %(<div class="section-search"><r:search:form below="#{path}" /></div>)) }
    say "pages #{REPORT_PAGES.join(', ')}: the search of technical reports keeps to #{path}"
  end

  def change_part(id, pattern, replacement)
    part = Page.find(id).parts.find_by!(name: "extended")
    part.update!(content: edit("Page #{id}", part.content, pattern, replacement))
  end

  def edit(what, text, pattern, replacement)
    found = text.to_s.scan(pattern).size
    abort "#{what}: expected #{pattern.inspect} once, and found it #{found} times. Nothing was changed." unless found == 1

    text.sub(pattern) { replacement }
  end

  def check
    texts = PagePart.pluck(:page_id, :content).map { |id, text| ["page #{id}", text] } +
            [Layout, Snippet].flat_map { |kind| kind.pluck(:name, :content).map { |name, text| ["#{kind.name.downcase} #{name}", text] } }
    left = texts.filter_map { |where, text| where if text.to_s.match?(/cse\.google\.com|class="gcse/) }
    abort "Google's search is still in #{left.uniq.join(', ')}. Nothing was changed." if left.any?
    say "checked: Google's search isn't used anywhere"
  end
end

NewSearch.run(apply: ENV["APPLY"] == "1")
