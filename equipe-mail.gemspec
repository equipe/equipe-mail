require_relative 'lib/equipe_mail/version'

Gem::Specification.new do |spec|
  spec.name = 'equipe-mail'
  spec.version = EquipeMail::VERSION
  spec.authors = [ 'Equipe' ]
  spec.summary = "How Equipe's Rails apps send mail through Resend and follow its delivery"
  spec.homepage = 'https://github.com/equipe/equipe-mail'
  spec.required_ruby_version = '>= 3.4'

  spec.files = Dir['lib/**/*.rb', 'README.md']
  spec.require_paths = [ 'lib' ]

  spec.add_dependency 'rails', '>= 8.0'
  spec.add_dependency 'resend', '>= 1.22'
end
