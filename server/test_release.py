import importlib.util,json,pathlib,tempfile,unittest
spec=importlib.util.spec_from_file_location('release',pathlib.Path(__file__).resolve().parents[1]/'tools/release.py');release=importlib.util.module_from_spec(spec);spec.loader.exec_module(release)
class ReleaseTests(unittest.TestCase):
 def test_release_activation_rollback_and_integrity_gate(self):
  with tempfile.TemporaryDirectory() as work:
   root=pathlib.Path(work);source=root/'source';source.mkdir();(source/'main.dart.js').write_text('first')
   checks=[{'stage':name,'passed':True} for name in ['analyze','flutter_tests','database','server_tests','real_voice','web_build']]
   first=release.publish(source,'v1.0.0',root/'releases',root/'runtime',checks)
   self.assertEqual((root/'runtime/current/main.dart.js').read_text(),'first')
   (source/'main.dart.js').write_text('second');second=release.publish(source,'v1.0.1',root/'releases',root/'runtime',checks)
   self.assertEqual((root/'runtime/current/main.dart.js').read_text(),'second')
   release.rollback(root/'runtime');self.assertEqual((root/'runtime/current/main.dart.js').read_text(),'first')
   (second/'web/main.dart.js').write_text('tampered')
   with self.assertRaises(ValueError):release.activate(second,root/'runtime')
   self.assertEqual((root/'runtime/current/main.dart.js').read_text(),'first')
   with self.assertRaises(ValueError):release.publish(source,'v1.0.2',root/'releases',root/'runtime',[{'stage':'analyze','passed':True}])
