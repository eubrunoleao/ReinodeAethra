shader_type spatial;
render_mode world_vertex_coords, cull_back, shadows_disabled;

uniform sampler2D albedo_texture : source_color, filter_linear_mipmap;
uniform sampler2D normal_texture : source_normal, filter_linear_mipmap;
uniform sampler2D orm_texture : source_color, filter_linear_mipmap;  // AO, Roughness, Metallic
uniform sampler2D_array billboard_atlas : source_color, filter_linear_mipmap;

uniform float wind_speed = 1.0;
uniform float wind_strength = 0.1;
uniform vec2 wind_direction = vec2(1.0, 0.0);
uniform float time = 0.0;
uniform float lod_factor = 0.0;
uniform bool is_billboard = false;
uniform float billboard_size = 1.0;
uniform vec4 color_variation = vec4(1.0, 1.0, 1.0, 1.0);

varying vec3 world_pos;
varying vec3 world_normal;
varying vec2 uv_coord;
varying float wind_phase;
varying int species_id;

void vertex() {
    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
    uv_coord = UV;
    
    // Custom data: x=wind_phase, y=lod_level, z=species_hash, w=reserved
    wind_phase = INSTANCE_CUSTOM.x;
    
    // Wind animation para vegetação
    if (!is_billboard) {
        float wind_time = time * wind_speed + wind_phase;
        vec3 wind_vec = vec3(wind_direction.x, 0.0, wind_direction.y) * wind_strength;
        float wind_noise = sin(wind_time + world_pos.x * 0.1 + world_pos.z * 0.1);
        VERTEX.xyz += wind_vec * wind_noise * (1.0 - VERTEX.y * 0.5);  // Menos vento na base
    }
    
    // Billboard logic
    if (is_billboard) {
        // Orientar para a câmera
        vec3 to_camera = normalize(CAMERA_POSITION - world_pos);
        vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), to_camera));
        vec3 up = cross(to_camera, right);
        
        MATRIX[0] = vec4(right * billboard_size, 0.0);
        MATRIX[1] = vec4(up * billboard_size, 0.0);
        MATRIX[2] = vec4(to_camera, 0.0);
    }
    
    // LOD fade
    float alpha = 1.0 - lod_factor;
    ALPHA = alpha;
}

void fragment() {
    vec3 albedo = texture(albedo_texture, uv_coord).rgb * color_variation.rgb;
    vec3 normal_map = texture(normal_texture, uv_coord).rgb * 2.0 - 1.0;
    vec3 orm = texture(orm_texture, uv_coord).rgb;
    
    // Alpha cutoff para folhas
    float alpha = texture(albedo_texture, uv_coord).a;
    if (alpha < 0.1) {
        discard;
    }
    
    // Normal mapping
    vec3 normal = world_normal;
    if (!is_billboard) {
        // TBN matrix aproximado
        vec3 tangent = normalize(cross(world_normal, vec3(0.0, 1.0, 0.0)));
        if (length(tangent) < 0.1) {
            tangent = normalize(cross(world_normal, vec3(1.0, 0.0, 0.0)));
        }
        vec3 bitangent = cross(world_normal, tangent);
        mat3 tbn = mat3(tangent, bitangent, world_normal);
        normal = normalize(tbn * normal_map);
    }
    
    ALBEDO = albedo;
    NORMAL = normal;
    ROUGHNESS = orm.g;
    METALLIC = orm.b;
    OCCLUSION = orm.r;
    ALPHA = alpha;
}

void light() {
    // Standard lighting
    DIFFUSE_LIGHT = vec3(0.0);
    SPECULAR_LIGHT = vec3(0.0);
}