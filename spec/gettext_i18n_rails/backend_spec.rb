# encoding: UTF-8
require "spec_helper"

FastGettext.silence_errors

describe GettextI18nRails::Backend do
  subject { GettextI18nRails::Backend.new }

  before do
    FastGettext.reload!
  end

  it "redirects calls to another I18n backend" do
    subject.backend.should_receive(:xxx).with(1,2)
    subject.xxx(1,2)
  end

  describe :available_locales do
    it "maps them to FastGettext" do
      FastGettext.should_receive(:available_locales).and_return [:xxx]
      subject.available_locales.should == [:xxx]
    end

    it "and returns an empty array when FastGettext.available_locales is nil" do
      FastGettext.should_receive(:available_locales).and_return nil
      subject.available_locales.should == []
    end
  end

  describe :translate do
    it "uses gettext when the key is translatable" do
      FastGettext.should_receive(:current_repository).and_return 'xy.z.u'=>'a'
      subject.translate('xx','u',:scope=>['xy','z']).should == 'a'
    end

    it "interpolates options" do
      FastGettext.should_receive(:current_repository).and_return 'ab.c'=>'a%{a}b'
      subject.translate('xx','c',:scope=>['ab'], :a => 'X').should == 'aXb'
    end

    it "keeps percent signs that are not part of a placeholder" do
      FastGettext.should_receive(:current_repository).and_return 'ab.g'=>'a%{a}b 5% c 100%'
      subject.translate('xx','g',:scope=>['ab'], :a => 'X').should == 'aXb 5% c 100%'
    end

    it "will not try and interpolate when there are no options given" do
      FastGettext.should_receive(:current_repository).and_return 'ab.d' => 'a%{a}b'
      subject.translate('xx', 'd', :scope=>['ab']).should == 'a%{a}b'
    end

    it "uses plural translation if count is given" do
      repo = {'ab.e' => 'existing'}
      repo.should_receive(:plural).and_return %w(single plural)
      repo.stub(:pluralisation_rule).and_return nil
      FastGettext.stub(:current_repository).and_return repo
      subject.translate('xx', 'ab.e', :count => 1).should == 'single'
      subject.translate('xx', 'ab.e', :count => 2).should == 'plural'
    end

    it "interpolates a count without plural translations" do
      repo = {'ab.e' => 'existing %{count}'}
      repo.should_receive(:plural).and_return []
      repo.stub(:pluralisation_rule).and_return lambda { |i| true }
      FastGettext.stub(:current_repository).and_return repo
      FastGettext.should_receive(:set_locale).with('xx').and_return('xx')
      FastGettext.should_receive(:set_locale).with(:en).and_return(:en)
      subject.translate('xx', 'ab.e', :count => 1).should == 'existing 1'
    end

    it "can translate with gettext using symbols" do
      FastGettext.should_receive(:current_repository).and_return 'xy.z.v'=>'a'
      subject.translate('xx',:v ,:scope=>['xy','z']).should == 'a'
    end

    it "can translate with gettext using a flat scope" do
      FastGettext.should_receive(:current_repository).and_return 'xy.z.x'=>'a'
      subject.translate('xx',:x ,:scope=>'xy.z').should == 'a'
    end

    it "passes non-gettext keys to default backend" do
      subject.backend.should_receive(:translate).with('xx', 'c', {}).and_return 'd'
      # TODO track down why this is called 3 times on 1.8 (only 1 time on 1.9)
      FastGettext.stub(:current_repository).and_return 'a'=>'b'
      subject.translate('xx', 'c', {}).should == 'd'
    end

    it "passes non-gettext keys to default backend without modifying frozen translation" do
      subject.backend.should_receive(:translate).with('xx', 'c', {}).and_return 'd'.freeze
      # TODO track down why this is called 3 times on 1.8 (only 1 time on 1.9)
      FastGettext.stub(:current_repository).and_return 'a'=>'b'
      subject.translate('xx', 'c', {}).should == 'd'
    end

    it 'temporarily sets the given locale' do
      FastGettext.should_receive(:set_locale).with('xx').and_return('xy')
      FastGettext.should_receive(:set_locale).with('xy').and_return('xx')
      FastGettext.should_receive(:set_locale).with(:en).and_return('xx')
      subject.backend.should_receive(:translate).with('xx', 'c', {}).and_return 'd'
      FastGettext.locale= 'xy'
      FastGettext.stub(:current_repository).and_return 'a'=>'b'
      subject.translate('xx', 'c', {}).should == 'd'
    end

    context "with fallbacks" do
      around do |example|
        original_fallbacks = I18n.fallbacks
        I18n.fallbacks = [:de]
        example.run
      ensure
        I18n.fallbacks = original_fallbacks
      end

      # Using a subclass so that we can safely include I18n::Backend::Fallbacks without affecting other tests
      let(:backend_klass) { Class.new(GettextI18nRails::Backend) }

      it "throws :exception for non-gettext keys missing in the locale" do
        backend = backend_klass.new
        backend.store_translations(:de, greeting: "Hallo")
        lambda { backend.translate(:en, :greeting, {}) }.should throw_symbol(:exception)
      end

      it "falls back to other locales for non-gettext keys with config.i18n.fallbacks" do
        # See I18n::Railtie in rails/rails where config.i18n.fallbacks takes effect for I18n::Backend::Fallbacks
        backend_klass.include(I18n::Backend::Fallbacks)

        subject = backend_klass.new
        subject.store_translations(:de, greeting: "Hallo")
        subject.translate(:en, :greeting, {}).should == "Hallo"
      end
    end

    if RUBY_VERSION > "1.9"
      it "produces UTF-8 when not using FastGettext to fix weird encoding bug" do
        subject.backend.should_receive(:translate).with('xx', 'c', {}).and_return 'ü'.force_encoding("US-ASCII")
        FastGettext.should_receive(:set_locale).with('xx').and_return('xx')
        FastGettext.should_receive(:set_locale).with(:en).and_return(:en)
        FastGettext.should_receive(:current_repository).and_return 'a'=>'b'
        result = subject.translate('xx', 'c', {})
        result.should == 'ü'
      end

      it "does not force_encoding on non-strings" do
        subject.backend.should_receive(:translate).with('xx', 'c', {}).and_return ['aa']
        FastGettext.should_receive(:set_locale).with('xx').and_return('xx')
        FastGettext.should_receive(:set_locale).with(:en).and_return(:en)
        FastGettext.should_receive(:current_repository).and_return 'a'=>'b'
        result = subject.translate('xx', 'c', {})
        result.should == ['aa']
      end
    end

    # TODO NameError is raised <-> wtf ?
    xit "uses the super when the key is not translatable" do
      lambda{subject.translate('xx','y',:scope=>['xy','z'])}.should raise_error(I18n::MissingTranslationData)
    end
  end

  describe "pluralization rules" do
    around do |example|
      # The rule is read through I18n.t.
      original, I18n.backend = I18n.backend, subject
      example.run
    ensure
      I18n.backend = original
    end

    before do
      FastGettext.stub(:current_repository).and_return({})
      subject.store_translations(:ja,
        i18n: { plural: { keys: [:other], rule: lambda { |_n| :other } } },
        apples: { other: "%{count} apples" })
    end

    it "applies the locale plural rule to non-gettext keys" do
      subject.translate(:ja, :apples, count: 1).should == "1 apples"
    end

    it "does not report a missing rule as a missing translation" do
      handler = I18n.exception_handler
      I18n.exception_handler = lambda { |exception, *| raise exception.to_exception }
      subject.store_translations(:xx, apples: { one: "one apple", other: "%{count} apples" })
      subject.translate(:xx, :apples, count: 1).should == "one apple"
    ensure
      I18n.exception_handler = handler
    end

    it "keeps one/other for locales without a rule" do
      subject.store_translations(:xx, apples: { one: "one apple", other: "%{count} apples" })
      subject.translate(:xx, :apples, count: 1).should == "one apple"
      subject.translate(:xx, :apples, count: 2).should == "2 apples"
    end
  end

  describe :interpolate do
    it "act as an identity function for an array" do
      translation = [:month, :day, :year]
      subject.send(:interpolate, translation, {}).should == translation
    end
  end
end
