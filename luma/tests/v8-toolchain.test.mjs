import test from 'node:test';
import assert from 'node:assert/strict';
import { validatePinnedToolchain } from '../src/core/build-toolchain.mjs';

test('pinned offline toolchain accepts only the exact vetted parser versions', () => {
 const ok=validatePinnedToolchain({typescript:'5.9.2',eslint:'9.34.0',nodeTypes:'22.18.0'});
 assert.equal(ok.valid,true);
 for(const patch of [{typescript:'5.9.3'},{eslint:'9.35.0'},{nodeTypes:'22.19.0'},{typescript:'5.9.2-pre'}]){
  const bad=validatePinnedToolchain({...{typescript:'5.9.2',eslint:'9.34.0',nodeTypes:'22.18.0'},...patch});
  assert.equal(bad.valid,false);
 }
});
test('the offline cache cannot assert Apple target certification',()=>{
 const r=validatePinnedToolchain({typescript:'5.9.2',eslint:'9.34.0',nodeTypes:'22.18.0'});
 assert.equal(r.targetCertified,false);
});
