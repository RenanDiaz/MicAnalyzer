# MicAnalyzer - Audio frequency analysis app
# NOTE: AudioKit 5.x has a completely different API and prefers Swift Package Manager.
# This Podfile uses AudioKit 4.x which maintains API compatibility with the existing code.
# For full modernization, migrate to SPM and AudioKit 5.x (requires code rewrite).

platform :ios, '15.0'

target 'MicAnalyzer' do
  use_frameworks!

  # AudioKit 4.x - last version with compatible API
  # For AudioKit 5.x, use Swift Package Manager instead
  pod 'AudioKit', '~> 4.11'
end

post_install do |installer|
  installer.pods_project.targets.each do |target|
    target.build_configurations.each do |config|
      config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '15.0'
    end
  end
end
