// Mip level seen at this pixel, from derivatives: textureQueryLod() does not
// exist in the Compatibility renderer, which phones without Vulkan fall back to
// (every leaf there was white).
#define LEAF_LOD(tex, uv) (0.5 * log2(max(max(dot(dFdx(uv) * vec2(textureSize(tex, 0)), dFdx(uv) * vec2(textureSize(tex, 0))), dot(dFdy(uv) * vec2(textureSize(tex, 0)), dFdy(uv) * vec2(textureSize(tex, 0)))), 1e-8)))
