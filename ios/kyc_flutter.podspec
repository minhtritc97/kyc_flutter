Pod::Spec.new do |s|
  s.name             = 'kyc_flutter'
  s.version          = '0.3.0'
  s.summary          = 'Front-camera lens data for the kyc_flutter face flow.'
  s.description      = <<-DESC
Reports the front camera's focal length so kyc_flutter can measure the
camera-to-face distance the same way on every phone.
                       DESC
  s.homepage         = 'https://github.com/minhtritc97/kyc_flutter'
  s.license          = { :file => '../LICENSE' }
  s.author           = 'Minh Tri'
  s.source           = { :path => '.' }
  s.source_files     = 'kyc_flutter/Sources/kyc_flutter/**/*.swift'
  s.resource_bundles = { 'kyc_flutter_privacy' => ['kyc_flutter/Sources/kyc_flutter/PrivacyInfo.xcprivacy'] }
  s.dependency 'Flutter'
  s.frameworks       = 'AVFoundation'
  s.platform         = :ios, '13.0'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version    = '5.0'
end
