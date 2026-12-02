# frozen_string_literal: true

require "spec_helper"

describe "Show awesome map" do
  include_context "with a component"
  let(:manifest_name) { "awesome_map" }

  let(:root_taxonomy) { create(:taxonomy, organization:) }
  let!(:taxonomy) { create(:taxonomy, parent: root_taxonomy, organization:) }
  let!(:proposal_component) { create(:proposal_component, :with_amendments_enabled, :with_geocoding_enabled, participatory_space: participatory_process) }
  let!(:proposal) { create(:proposal, component: proposal_component, latitude: 40, longitude: 2, taxonomies: [taxonomy]) }
  let(:emendation) { build(:proposal, component: proposal_component, latitude: 42, longitude: 4) }
  let!(:proposal_amendment) { create(:proposal_amendment, amendable: proposal, emendation:) }
  let!(:accepted_proposal) { create(:proposal, :accepted, title: { en: "Accepted proposal" }, component: proposal_component, latitude: 40, longitude: -50) }
  let!(:evaluating_proposal) { create(:proposal, :evaluating, title: { en: "Evaluating proposal" }, component: proposal_component, latitude: 30, longitude: 45) }
  let!(:not_answered_proposal) { create(:proposal, :not_answered, title: { en: "Not answered proposal" }, component: proposal_component, latitude: 70, longitude: 6) }
  let!(:withdrawn_proposal) { create(:proposal, :withdrawn, title: { en: "Withdrawn proposal" }, component: proposal_component, latitude: 60, longitude: -30) }
  let!(:rejected_proposal) { create(:proposal, :rejected, title: { en: "Rejected proposal" }, component: proposal_component, latitude: 10, longitude: 80) }
  let!(:user) { create(:user, :confirmed, organization:) }
  let(:active_step_id) { component.participatory_space.active_step.id }
  let(:settings) do
    {
      menu_amendments: show_amendments,
      menu_meetings: show_meetings
    }
  end

  let(:step_settings) do
    {
      show_accepted:,
      show_evaluating:,
      show_rejected:,
      show_withdrawn:,
      show_not_answered:
    }
  end
  let(:show_accepted) { true }
  let(:show_evaluating) { true }
  let(:show_rejected) { true }
  let(:show_withdrawn) { true }
  let(:show_not_answered) { true }

  let(:show_amendments) { true }
  let(:show_meetings) { true }
  let(:map_config) do
    {
      provider: :osm,
      # api_key: "foo",
      # static: { url: "https://image.maps.ls.hereapi.com/mia/1.6/mapview" }
      dynamic: {
        tile_layer: {
          url: "/tile-0.png"
        }
      }
    }
  end

  before do
    allow(Decidim.config).to receive(:maps).and_return(map_config)
    component.update!(step_settings: { active_step_id => step_settings })
    component.update!(settings: { taxonomy_filters: root_taxonomy.taxonomy_filters.ids })
    visit_component
  end

  it "shows the map" do
    within "[data-content]" do
      expect(page).to have_no_content("maximum complexity")
      expect(page).to have_css(".awesome-map")
      expect(page).to have_css("#awesome-map")
      errors = page.driver.browser.logs.get(:browser)

      errors.each do |error|
        expect(error.message).not_to include("map.js"), error.message if error.level == "SEVERE"
      end
    end
  end

  it "has AwesomeMap javascript and CSS" do
    within "head", visible: :all do
      expect(page).to have_xpath("//link[@rel='stylesheet'][contains(@href,'decidim_decidim_awesome_map')]", visible: :all)
      expect(page).to have_xpath("//link[@rel='stylesheet'][contains(@href,'decidim_map')]", visible: :all)
    end
    within("[data-content]", visible: :all) do
      expect(page).to have_xpath("//script[contains(@src,'decidim_decidim_awesome_map')]", visible: :all)
      expect(page).to have_xpath("//script[contains(@src,'decidim_map')]", visible: :all)
    end
  end

  it "shows taxonomies and colors" do
    # To ensure the map is loaded
    sleep(1)
    within ".awesome-map" do
      expect(page.body).to have_content(".awesome_map-taxonomy_#{root_taxonomy.id}")
      expect(page.body).to have_content(".awesome_map-taxonomy_#{taxonomy.id}")
    end
  end

  context "when step settings are all true" do
    it "shows all proposals markers" do
      sleep(3)
      expect(page.body).to have_css("div[title='#{accepted_proposal.title["en"]}']")
      expect(page.body).to have_css("div[title='#{evaluating_proposal.title["en"]}']")
      expect(page.body).to have_css("div[title='#{rejected_proposal.title["en"]}']")
      expect(page.body).to have_css("div[title='#{not_answered_proposal.title["en"]}']")
    end
  end

  context "when the proposal has formatted text" do
    let(:formatted_title) { "Title with <b>tags</b>" }
    let!(:formatted_proposal) { create(:proposal, title: { en: formatted_title }, component: proposal_component, latitude: 20, longitude: 20) }

    before { visit_component }

    it "shows the title as text in the popup" do
      sleep(3)
      find("div[title='#{formatted_title}']").click
      within ".leaflet-popup-content .card__list-title" do
        expect(page).to have_content(formatted_title)
        expect(page).to have_no_css("b")
      end
    end
  end

  context "when the proposal body has HTML" do
    let(:html_body) { %(<p>First paragraph</p><p>Second <b>paragraph</b><img src="x" onerror="window.awesomeMapBodyRan = true"></p>) }
    let!(:html_proposal) { create(:proposal, title: { en: "Proposal with HTML" }, body: { en: html_body }, component: proposal_component, latitude: 20, longitude: 20) }

    before { visit_component }

    it "shows the body as text without running it" do
      sleep(3)
      find("div[title='Proposal with HTML']").click
      within ".leaflet-popup-content .description" do
        expect(page).to have_content("First paragraph Second paragraph")
        expect(page).to have_no_css("b")
        expect(page).to have_no_css("img")
      end
      expect(page.evaluate_script("window.awesomeMapBodyRan")).to be_nil
    end
  end

  context "when the proposal body has escaped tags" do
    let(:escaped_body) { %(<p>Text &lt;img src=x onerror="window.awesomeMapEscapedRan = true"&gt;</p><script>window.awesomeMapScriptRan = true</script>) }
    let!(:escaped_proposal) { create(:proposal, title: { en: "Proposal with escaped tags" }, body: { en: escaped_body }, component: proposal_component, latitude: 20, longitude: 20) }

    before { visit_component }

    it "shows the tags as text" do
      sleep(3)
      find("div[title='Proposal with escaped tags']").click
      within ".leaflet-popup-content .description" do
        expect(page).to have_content("<img src=x")
        expect(page).to have_no_content("awesomeMapScriptRan")
        expect(page).to have_no_css("img")
      end
      expect(page.evaluate_script("window.awesomeMapEscapedRan")).to be_nil
      expect(page.evaluate_script("window.awesomeMapScriptRan")).to be_nil
    end
  end

  context "when the proposal has hashtags written before Decidim 0.31" do
    let!(:hashtag_proposal) { create(:proposal, title: { en: "Proposal with hashtags" }, body: { en: "<p>Body text gid://decidim-app/Decidim::Hashtag/1/_park</p>" }, component: proposal_component, latitude: 20, longitude: 20) }

    before { visit_component }

    it "does not show them in the popup" do
      sleep(3)
      find("div[title='Proposal with hashtags']").click
      within ".leaflet-popup-content" do
        expect(page).to have_content("Body text")
        expect(page).to have_no_content("park")
        expect(page).to have_no_css("a[href*='/search']")
      end
    end
  end

  context "when step settings are all false" do
    let(:show_accepted) { false }
    let(:show_evaluating) { false }
    let(:show_rejected) { false }
    let(:show_withdrawn) { false }
    let(:show_not_answered) { false }

    it "does not show any proposal" do
      sleep(3)
      expect(page.body).to have_no_css("div[title='#{accepted_proposal.title["en"]}']")
      expect(page.body).to have_no_css("div[title='#{evaluating_proposal.title["en"]}']")
      expect(page.body).to have_no_css("div[title='#{rejected_proposal.title["en"]}']")
      expect(page.body).to have_no_css("div[title='#{withdrawn_proposal.title["en"]}']")
    end
  end

  context "when only the not answered option is enabled" do
    let(:show_accepted) { false }
    let(:show_evaluating) { false }
    let(:show_rejected) { false }
    let(:show_withdrawn) { false }
    let(:show_not_answered) { true }

    it "only shows proposal without state" do
      sleep(3)
      expect(page.body).to have_no_css("div[title='#{accepted_proposal.title["en"]}']")
      expect(page.body).to have_no_css("div[title='#{evaluating_proposal.title["en"]}']")
      expect(page.body).to have_no_css("div[title='#{rejected_proposal.title["en"]}']")
      expect(page.body).to have_no_css("div[title='#{withdrawn_proposal.title["en"]}']")
    end
  end

  context "when taxonomy is removed from the proposal" do
    before do
      proposal.update!(taxonomies: [])
      visit_component
    end

    it "doesn't show the taxonomy on the map menu" do
      sleep(1)
      within ".awesome-map" do
        expect(page).to have_no_content(root_taxonomy.name)
        expect(page).to have_no_content(taxonomy.name)
      end
    end
  end

  # TODO: figure out a way to test leaflet without any map provider
  # it "shows the proposal component as a menu" do
  #   expect(page.body).to have_content(".awesome_map-component_#{component.id}")
  # end

  # it "shows amendments as a menu" do
  #   expect(page.body).to have_content(".awesome_map-amendments_#{component.id}")
  # end

  # context "when hiding admendments" do
  #   let(:show_amendments) { false }

  #   it "do not show the admendments menu item" do
  #   end
  # end

  # context "when hiding meetings" do
  #   let(:show_meetings) { true }

  #   it "do not show the meetings menu item" do
  #   end
  # end
end
