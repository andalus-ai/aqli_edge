#
# To learn more about a Podspec see http://guides.cocoapods.org/syntax/podspec.html.
# Run `pod lib lint aqli_edge.podspec` to validate before publishing.
#
Pod::Spec.new do |s|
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
  s.vendored_libraries = Dir['Libraries/*.dylib'].reject do |library|
    File.basename(library) == 'libtensorflowlite_c.dylib'
  end

  # If your plugin requires a privacy manifest, for example if it collects user
  # data, update the PrivacyInfo.xcprivacy file to describe your plugin's
  # privacy impact, and then uncomment this line. For more information,
  # see https://developer.apple.com/documentation/bundleresources/privacy_manifest_files
  # s.resource_bundles = {'aqli_edge_privacy' => ['Resources/PrivacyInfo.xcprivacy']}

  s.dependency 'FlutterMacOS'

  s.platform = :osx, '14.0'
  s.pod_target_xcconfig = {
    'DEFINES_MODULE' => 'YES',
    'HEADER_SEARCH_PATHS' => '$(inherited) "${PODS_TARGET_SRCROOT}/../native/include" "${PODS_TARGET_SRCROOT}/../native/generated/include"',
    'LD_RUNPATH_SEARCH_PATHS' => '$(inherited) @loader_path @executable_path/../Frameworks @rpath'
  }
  s.swift_version = '5.0'
end
