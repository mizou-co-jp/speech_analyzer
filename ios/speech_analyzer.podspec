#
# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html.
# Run `pod lib lint speech_analyzer.podspec` to validate before publishing.
#
Pod::Spec.new do |s|
  s.name             = 'speech_analyzer'
  s.version          = '0.1.0'
  s.summary          = 'Flutter bindings for Apple SpeechAnalyzer (iOS 26).'
  s.description      = <<-DESC
Flutter bindings for Apple SpeechAnalyzer (iOS 26).
                       DESC
  s.homepage         = 'https://github.com/mizou-co-jp/speech_analyzer'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'mizou' => 'https://github.com/mizou-co-jp' }
  s.source           = { :path => '.' }
  s.source_files = 'speech_analyzer/Sources/speech_analyzer/**/*'
  s.dependency 'Flutter'
  s.platform = :ios, '26.0'

  # Flutter.framework does not contain a i386 slice.
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version = '5.9'

  # If your plugin requires a privacy manifest, for example if it uses any
  # required reason APIs, update the PrivacyInfo.xcprivacy file to describe your
  # plugin's privacy impact, and then uncomment this line. For more information,
  # see https://developer.apple.com/documentation/bundleresources/privacy_manifest_files
  s.resource_bundles = {'speech_analyzer_privacy' => ['speech_analyzer/Sources/speech_analyzer/PrivacyInfo.xcprivacy']}
end
