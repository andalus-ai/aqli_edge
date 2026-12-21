#
# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html.
# Run `pod lib lint aqli_edge.podspec` to validate before publishing.
#
Pod::Spec.new do |s|
  native_runtime_source = File.expand_path('../native/src/aqli_edge_runtime.c', __dir__)
  unless File.exist?(native_runtime_source)
    raise "Missing Aqli Edge native runtime source: #{native_runtime_source}"
  end

  s.name             = 'aqli_edge'
  s.version          = '0.0.1'
  s.summary          = 'Aqli native mobile and edge runtime bridge.'
  s.description      = <<-DESC
Flutter bridge for Aqli-generated native mobile runtimes, including
mobile-safe LiteRT and ONNX adapter surfaces.
                       DESC
  s.homepage         = 'https://kayys.tech/aqli'
  s.license          = { :file => '../LICENSE' }
  s.author           = 'Kayys'
  s.source           = { :path => '.' }
  s.source_files = 'Classes/**/*', '../native/include/**/*.h', '../native/generated/include/**/*.h'
  s.public_header_files = 'Classes/**/*.h', '../native/include/**/*.h', '../native/generated/include/**/*.h'

  # The Aqli builder stages validated dynamic XCFrameworks here. Keep this
  # optional so source-only development and CI remain usable before artifacts
  # are supplied; when present, CocoaPods embeds them in the host app.
  vendored_xcframeworks = Dir.glob(File.join(__dir__, 'Frameworks', '*.xcframework')).sort
  s.vendored_frameworks = vendored_xcframeworks unless vendored_xcframeworks.empty?
  s.dependency 'Flutter'
  s.platform = :ios, '13.0'

  # Flutter.framework does not contain a i386 slice.
  s.pod_target_xcconfig = {
    'DEFINES_MODULE' => 'YES',
    'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386',
    'HEADER_SEARCH_PATHS' => '$(inherited) "${PODS_TARGET_SRCROOT}/../native/include" "${PODS_TARGET_SRCROOT}/../native/generated/include"'
  }
  s.swift_version = '5.0'

  # If your plugin requires a privacy manifest, for example if it uses any
  # required reason APIs, update the PrivacyInfo.xcprivacy file to describe your
  # plugin's privacy impact, and then uncomment this line. For more information,
  # see https://developer.apple.com/documentation/bundleresources/privacy_manifest_files
  # s.resource_bundles = {'aqli_edge_privacy' => ['Resources/PrivacyInfo.xcprivacy']}
end
