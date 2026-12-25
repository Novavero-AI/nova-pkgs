#pragma shader_stage(fragment)

float4 main(float2 at : TEXCOORD0) : SV_TARGET {
  return float4(at, 0.0, 1.0);
}
