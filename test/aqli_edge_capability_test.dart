import 'package:flutter_test/flutter_test.dart';
import 'package:aqli_edge/aqli_edge_capability.dart';
import 'package:aqli_edge/aqli_edge_profile.dart';

Map<String,Object?> sample({int version=1,bool available=true,bool compatible=true,bool runnable=true,bool verified=false,bool offline=false}) => {
 'schemaVersion':version,'runtime':{'name':'aqli_edge','version':'1','origin':'builder'},
 'target':{'platform':'android','abis':['arm64-v8a']},
 'formats':[{'id':'litert','policy':'execution-priority'}],
 'backends':[{'id':'litert-lm','linked':true,'packaged':true,'verified':false}],
 'operations':[{'id':'text-generation','declared':true,'available':available,'compatible':compatible,'runnable':runnable,'verified':verified,'offline':offline,'backend':'litert-lm'}],
 'artifacts':[]
};
void main() {
 test('parses readiness without conflating runnable, verified and offline',(){
  final m=AqliEdgeCapabilityManifest.fromJsonMap(sample());
  expect(m.canRun('text-generation'),isTrue);
  expect(m.isVerified('text-generation'),isFalse);
  expect(m.isOfflineCapable('text-generation'),isFalse);
  expect(m.backends.single.available,isTrue);
 });
 test('fails closed unless all execution readiness states are true',(){
  for(final m in [sample(available:false),sample(compatible:false),sample(runnable:false)]) {
   expect(AqliEdgeCapabilityManifest.fromJsonMap(m).canRun('text-generation'),isFalse);
  }
 });
 test('rejects unsupported schema versions',(){
  expect(()=>AqliEdgeCapabilityManifest.fromJsonMap(sample(version:2)),throwsFormatException);
 });
 test('unknown operation identifiers are unavailable',(){
  final m=AqliEdgeCapabilityManifest.fromJsonMap(sample());
  expect(m.canRun('future-operation'),isFalse);
  expect(m.operation('future-operation'),isNull);
 });
 test('legacy feature flags never imply native execution readiness',(){
  final m=AqliEdgeCapabilityManifest.fromLegacyProfile(const AqliEdgeProfile(features:{AqliEdgeFeature.speechToText}));
  expect(m.isLegacyFallback,isTrue);
  expect(m.operation('speech-to-text')?.declared,isTrue);
  expect(m.canRun('speech-to-text'),isFalse);
 });
 test('offline capability requires a runnable operation',(){
  final m=AqliEdgeCapabilityManifest.fromJsonMap(sample(runnable:false,offline:true));
  expect(m.isOfflineCapable('text-generation'),isFalse);
 });
}
