shader_type spatial;
render_mode world_vertex_coords, shadows_disabled, cull_back;

uniform float terrain_height_scale : hint_range(0, 5000) = 2000.0;
uniform float terrain_uv_scale : hint_range(1, 200) = 50.0;
uniform float tessellation_max : hint_range(1, 16) = 8.0;
uniform float tessellation_distance : hint_range(10, 500) = 200.0;
uniform bool enable_tessellation : hint_default = true = true;
uniform bool enable_triplanar : hint_default = true = true;

uniform sampler2D heightmap : hint_white, filter_linear_mipmap;
uniform sampler2D splatmap : hint_white, filter_linear_mipmap;
uniform sampler2D normalmap : hint_normal, filter_linear_mipmap;

// Texture Arrays para 4 layers × N biomas
uniform sampler2D_array texture_array_albedo : source_color, filter_linear_mipmap;
uniform sampler2D_array texture_array_normal : source_normal, filter_linear_mipmap;
uniform sampler2D_array texture_array_orm : source_color, filter_linear_mipmap;  // AO(R), Roughness(G), Metallic(B)

uniform vec4 layer_tiling[4] = { vec4(50.0), vec4(50.0), vec4(50.0), vec4(50.0) };
uniform vec4 layer_offset[4] = { vec4(0.0), vec4(0.0), vec4(0.0), vec4(0.0) };

// Biome blending
uniform int biome_layer_indices[4];  // Índices no texture array para as 4 layers do bioma atual
uniform vec4 biome_blend_weights = vec4(1.0, 0.0, 0.0, 0.0);  // Blend entre biomas
uniform int biome_blend_indices[4];  // Índices dos biomas no blend

// Fog/Atmosphere
uniform vec3 fog_color = vec3(0.5, 0.6, 0.7);
uniform float fog_density = 0.001;
uniform float fog_height_falloff = 0.1;
uniform float camera_height = 0.0;

// Wind
uniform float wind_speed = 1.0;
uniform float wind_strength = 0.1;
uniform vec2 wind_direction = vec2(1.0, 0.0);
uniform float time = 0.0;

// Vertex displacement (wind na vegetação - não no terreno, mas útil para grama no terreno)
uniform float vertex_wind_strength = 0.0;

varying vec2 uv_splat;
varying vec2 uv_detail;
varying vec3 world_pos;
varying vec3 world_normal;
varying float height_value;
varying float lod_factor;
varying vec4 splat_weights;

void vertex() {
    // Height displacement do heightmap
    float height = texture(heightmap, UV).r * terrain_height_scale;
    
    // Triplanar UV calculation para vertex normal
    vec3 object_normal = NORMAL;
    vec3 tangent = vec3(TANGENT.xyz);
    vec3 bitangent = cross(object_normal, tangent) * TANGENT.w;
    
    // Sample heightmap para normal derivation (se não tiver normalmap)
    float h_center = height;
    float h_scale = terrain_height_scale / 512.0;  // Aproximado
    
    // Tessellation
    if (enable_tessellation) {
        float dist = distance(VERTEX, CAMERA_POSITION);
        float tess = smoothstep(tessellation_distance, 0.0, dist) * tessellation_max;
        TESSELLATION_EDGE = tess;
        TESSELLATION_INNER = tess;
    }
    
    // Apply height
    VERTEX.y += height;
    
    // World position
    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    
    // UVs
    uv_splat = UV;  // 0-1 para splatmap
    uv_detail = UV * terrain_uv_scale;  // Tiled para detail textures
    
    // Height value para fragment
    height_value = height;
    
    // LOD factor baseado em distância
    float dist = distance(world_pos, CAMERA_POSITION);
    lod_factor = smoothstep(100.0, 500.0, dist);
    
    // Pass normal para fragment (reconstruída do normalmap)
    // Normal será calculada no fragment via normalmap sampling
}

void fragment() {
    // Sample splatmap
    vec4 weights = texture(splatmap, uv_splat);
    weights = weights / max(dot(weights, vec4(1.0)), 0.001);
    
    // Biome blending: se temos blend weights, interpolar layers
    vec4 final_weights = weights;
    if (biome_blend_weights.y > 0.01 || biome_blend_weights.z > 0.01 || biome_blend_weights.w > 0.01) {
        // Sample splatmaps dos outros biomas (requer splatmaps adicionais ou blend procedural)
        // Por simplicidade, usamos weights base + blend procedural por altura/inclinação
    }
    
    splat_weights = final_weights;
    
    // Triplanar sampling function
    vec3 triplanar_sample(sampler2D_array tex_array, int layer_idx, vec3 world_pos, vec3 normal, float tiling, vec2 offset) {
        vec3 abs_normal = abs(normal);
        vec3 blend_weights = max(abs_normal - 0.2, 0.0);
        blend_weights = blend_weights / max(dot(blend_weights, vec3(1.0)), 0.001);
        
        // Projeções
        vec2 uv_xy = world_pos.xy * tiling + offset;
        vec2 uv_xz = world_pos.xz * tiling + offset;
        vec2 uv_yz = world_pos.yz * tiling + offset;
        
        vec3 sample_xy = texture(tex_array, vec3(uv_xy, float(layer_idx))).rgb;
        vec3 sample_xz = texture(tex_array, vec3(uv_xz, float(layer_idx))).rgb;
        vec3 sample_yz = texture(tex_array, vec3(uv_yz, float(layer_idx))).rgb;
        
        return sample_xy * blend_weights.z + sample_xz * blend_weights.y + sample_yz * blend_weights.x;
    }
    
    // Sample normalmap do terrain (object space -> world space)
    vec3 terrain_normal_map = texture(normalmap, uv_splat).rgb;
    vec3 terrain_normal = terrain_normal_map * 2.0 - 1.0;
    terrain_normal.y = sqrt(max(0.0, 1.0 - dot(terrain_normal.xz, terrain_normal.xz)));
    
    // Convert to world space (aproximado - ideal usa TBN matrix)
    // Para triplanar, normal vem do blend
    // Usamos normal do heightmap via derivative se não tiver normalmap
    
    // Accumulators
    vec3 albedo = vec3(0.0);
    vec3 normal_accum = vec3(0.0, 1.0, 0.0);
    float roughness = 0.8;
    float metallic = 0.0;
    float occlusion = 1.0;
    float height_blend = 0.0;
    
    // Blend das 4 layers
    for (int i = 0; i < 4; i++) {
        float w = final_weights[i];
        if (w < 0.001) continue;
        
        int layer_idx = biome_layer_indices[i];
        float tiling = layer_tiling[i].x;
        vec2 offset = layer_offset[i].xy;
        
        // Triplanar samples
        vec3 layer_albedo = triplanar_sample(texture_array_albedo, layer_idx, world_pos, terrain_normal, tiling, offset);
        vec3 layer_normal_ts = triplanar_sample(texture_array_normal, layer_idx, world_pos, terrain_normal, tiling, offset);
        vec3 layer_orm = triplanar_sample(texture_array_orm, layer_idx, world_pos, terrain_normal, tiling, offset);
        
        // Convert normal from tangent space (triplanar approximation)
        vec3 layer_normal_ws = layer_normal_ts * 2.0 - 1.0;
        layer_normal_ws.y = sqrt(max(0.0, 1.0 - dot(layer_normal_ws.xz, layer_normal_ws.xz)));
        
        // Height blending (parallax-style)
        float layer_height = layer_orm.a;  // Height no alpha do ORM
        height_blend += layer_height * w;
        
        albedo += layer_albedo * w;
        normal_accum += layer_normal_ws * w;
        roughness += layer_orm.g * w;
        metallic += layer_orm.b * w;
        occlusion += layer_orm.r * w;
    }
    
    // Normalize accumulated normal
    vec3 final_normal = normalize(normal_accum);
    
    // Blend com terrain normal
    final_normal = normalize(mix(terrain_normal, final_normal, 0.7));
    
    // Fog
    float fog_factor = 1.0 - exp(-fog_density * distance(world_pos, CAMERA_POSITION));
    fog_factor *= 1.0 - smoothstep(0.0, 1000.0, abs(world_pos.y - camera_height)) * fog_height_falloff;
    
    ALBEDO = albedo;
    NORMAL = final_normal;
    ROUGHNESS = clamp(roughness, 0.05, 1.0);
    METALLIC = clamp(metallic, 0.0, 1.0);
    OCCLUSION = clamp(occlusion, 0.0, 1.0);
    
    // Fog no emission para atmospheric scattering
    EMISSION = fog_color * fog_factor * 0.3;
    
    // Distance fog no alpha para depth prepass
    ALPHA = 1.0 - fog_factor * 0.5;
}

void light() {
    // Custom lighting para melhor performance
    // Usa BRDF padrão do Godot
    DIFFUSE_LIGHT = vec3(0.0);
    SPECULAR_LIGHT = vec3(0.0);
    
    // Standard Lambert + GGX
    // Godot faz isso automaticamente se não sobrescrevermos
    // Mas podemos otimizar para terreno
    
    // Self-shadowing baseado em height
    float shadow_factor = 1.0 - smoothstep(0.0, 0.3, height_value) * 0.2;
    DIFFUSE_LIGHT *= shadow_factor;
}