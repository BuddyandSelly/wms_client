# frozen_string_literal: true

lib = File.expand_path('lib', __dir__)
$LOAD_PATH.unshift(lib) unless $LOAD_PATH.include?(lib)
require 'wms_client/version'

Gem::Specification.new do |spec|
  spec.name          = 'wms_client'
  spec.version       = WmsClient::VERSION
  spec.authors       = ['Buddy and Selly']

  spec.summary       = "Ruby client for the Buddy WMS REST API, with plenty_client's interface."
  spec.description   = 'The Buddy WMS answers the Plentymarkets REST API the same way, so this gem is plenty_client ' \
                       'under the WmsClient namespace. It lets an app talk to Plenty and to the WMS side by side.'
  spec.homepage      = 'https://github.com/BuddyandSelly/wms_client'
  spec.license       = 'MIT'

  spec.files         = `git ls-files -z`.split("\x0").reject do |f|
    f.match(%r{^(test|spec|features)/})
  end
  spec.bindir        = 'exe'
  spec.executables   = spec.files.grep(%r{^exe/}) { |f| File.basename(f) }
  spec.require_paths = ['lib']

  spec.required_ruby_version = '>= 3.2'

  spec.add_dependency 'faraday', '>= 2.0'
  # The retry middleware moved out of faraday core in 2.0, and the typhoeus
  # adapter out of typhoeus itself.
  spec.add_dependency 'faraday-retry', '>= 2.0'
  spec.add_dependency 'faraday-typhoeus', '>= 2.0'
  spec.add_dependency 'json', '>= 2.0'
  spec.add_dependency 'typhoeus', '>= 1.4'

  # The apps send their bodies with ActiveSupport's JSON, which the Mirror specs check its arguments against.
  spec.add_development_dependency 'activesupport', '>= 7.0'
  spec.add_development_dependency 'bundler', '>= 2.4'
  spec.add_development_dependency 'guard-rspec', '~> 4.7'
  spec.add_development_dependency 'pry', '~> 0.15'
  spec.add_development_dependency 'rake', '~> 13.0'
  spec.add_development_dependency 'rspec', '~> 3.13'
  spec.add_development_dependency 'rubocop', '~> 1.90'
  spec.add_development_dependency 'simplecov', '~> 1.1'
  # WmsClient::Mirror runs on Temporal. It is no runtime dependency: an app that mirrors adds
  # `gem 'temporalio'` itself (Ruby >= 3.3), and the rest of the gem works without it.
  spec.add_development_dependency 'temporalio', '~> 1.12'
  spec.add_development_dependency 'webmock', '~> 3.26'
end
