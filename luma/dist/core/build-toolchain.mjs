// Ensures an explicitly provided local static-analysis cache uses the exact pinned parser toolchain.
export const PINNED_STATIC_TOOLCHAIN = Object.freeze({ typescript:'5.9.2', eslint:'9.34.0', nodeTypes:'22.18.0' });
export function validatePinnedToolchain(candidate){
 const errors=[];
 if(!candidate||typeof candidate!=='object'||Array.isArray(candidate))errors.push('toolchain version record required');
 else for(const [key,version] of Object.entries(PINNED_STATIC_TOOLCHAIN))if(candidate[key]!==version)errors.push(`${key} must be exactly ${version}`);
 return {valid:errors.length===0,versions:{...PINNED_STATIC_TOOLCHAIN},targetCertified:false,errors};
}
