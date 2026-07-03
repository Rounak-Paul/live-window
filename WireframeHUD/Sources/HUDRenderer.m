#import "HUDRenderer.h"
#import "HUDLayout.h"
#import "TextBuilder.h"
#import "WFHShaderTypes.h"
#import "Feeds/FeedManager.h"

enum { kParticleCount = 240 };
static const float kTerminalFontPt = 13.0f;
static const float kTerminalLineSpacing = 1.10f;

static matrix_float4x4 perspectiveMatrix(float fovyRadians, float aspect, float near, float far) {
    float ys = 1.0f / tanf(fovyRadians * 0.5f);
    float xs = ys / aspect;
    float zs = far / (near - far);
    return (matrix_float4x4){{
        {xs, 0, 0, 0},
        {0, ys, 0, 0},
        {0, 0, zs, -1},
        {0, 0, near * zs, 0},
    }};
}

static matrix_float4x4 lookAtMatrix(vector_float3 eye, vector_float3 center, vector_float3 up) {
    vector_float3 f = simd_normalize(center - eye);
    vector_float3 s = simd_normalize(simd_cross(f, up));
    vector_float3 u = simd_cross(s, f);
    return (matrix_float4x4){{
        {s.x, u.x, -f.x, 0},
        {s.y, u.y, -f.y, 0},
        {s.z, u.z, -f.z, 0},
        {-simd_dot(s, eye), -simd_dot(u, eye), simd_dot(f, eye), 1},
    }};
}

typedef NS_ENUM(NSInteger, WFHBlend) {
    WFHBlendNone,
    WFHBlendAdditive,
    WFHBlendPremultiplied,
};

@implementation HUDRenderer {
    MTKView *_view;
    id<MTLDevice> _device;
    id<MTLCommandQueue> _queue;
    GlyphAtlas *_atlas;
    TerrainMesh *_mesh;
    TerminalSession *_session;
    __weak TerminalView *_terminalView;
    HUDLayout *_layout;

    id<MTLRenderPipelineState> _particlePipe;
    id<MTLRenderPipelineState> _terrainPipe;
    id<MTLRenderPipelineState> _textPipe;
    id<MTLRenderPipelineState> _solidPipe;
    id<MTLRenderPipelineState> _thresholdPipe;
    id<MTLRenderPipelineState> _blurPipe;
    id<MTLRenderPipelineState> _compositePipe;

    id<MTLTexture> _sceneTex;
    id<MTLTexture> _bloomA;
    id<MTLTexture> _bloomB;

    id<MTLBuffer> _particleBuffer;
    id<MTLBuffer> _hudBuffer;
    NSUInteger _hudVertexCount;
    id<MTLBuffer> _termTextBuffer;
    NSUInteger _termTextVertexCount;
    id<MTLBuffer> _termSolidBuffer;
    NSUInteger _termSolidVertexCount;

    double _startTime;
    double _flashTime;
    float _scale;
    CGSize _drawableSize;
    CGRect _termRegionPx;
    float _termCellW, _termCellH;
    int _termCols, _termRows;
    BOOL _termNeedsRebuild;
    BOOL _lastAliveState;
}

- (instancetype)initWithView:(MTKView *)view
                      device:(id<MTLDevice>)device
                       atlas:(GlyphAtlas *)atlas
                        mesh:(TerrainMesh *)mesh
                     session:(TerminalSession *)session
                terminalView:(TerminalView *)terminalView {
    self = [super init];
    if (!self) return nil;
    _view = view;
    _device = device;
    _atlas = atlas;
    _mesh = mesh;
    _session = session;
    _terminalView = terminalView;
    _queue = [device newCommandQueue];
    _startTime = CACurrentMediaTime();
    _flashTime = -100;
    _scale = 2.0f;
    _lastAliveState = YES;
    _termNeedsRebuild = YES;

    id<MTLLibrary> library = [self compileLibrary];
    [self buildPipelinesWithLibrary:library];
    [self buildParticles];
    _layout = [[HUDLayout alloc] initWithAtlas:atlas hasTerminal:session != nil];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(feedUpdated:)
                                                 name:WFHFeedUpdatedNotification
                                               object:nil];
    if (session) {
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(terminalStateChanged:)
                                                     name:WFHTerminalStateChangedNotification
                                                   object:session];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)feedUpdated:(NSNotification *)note {
    LiveFeed *feed = note.object;
    // Telemetry ticks every 5s; only the rarer network feeds earn a bloom pulse.
    if (![feed.name isEqualToString:WFHFeedTelemetry]) {
        _flashTime = CACurrentMediaTime();
    }
}

- (void)terminalStateChanged:(NSNotification *)note {
    _termNeedsRebuild = YES;
}

#pragma mark - Setup

/// Concatenates the bundled .metal sources (common structs first) and
/// compiles them at runtime, which keeps the build working with Command Line
/// Tools only. A compile failure here is unrecoverable and exits with a log.
- (id<MTLLibrary>)compileLibrary {
    NSArray<NSString *> *files = @[
        @"ShaderCommon", @"Particles", @"Wireframe", @"TextSDF", @"Post"
    ];
    NSMutableString *source = [NSMutableString string];
    for (NSString *name in files) {
        NSString *path = [[NSBundle mainBundle] pathForResource:name
                                                         ofType:@"metal"
                                                    inDirectory:@"Shaders"];
        NSString *chunk = path ? [NSString stringWithContentsOfFile:path
                                                            encoding:NSUTF8StringEncoding
                                                               error:NULL] : nil;
        if (!chunk) {
            NSLog(@"[renderer] missing shader source %@.metal — bundle is broken", name);
            exit(1);
        }
        [source appendString:chunk];
        [source appendString:@"\n"];
    }
    NSError *error;
    id<MTLLibrary> library = [_device newLibraryWithSource:source
                                                   options:[MTLCompileOptions new]
                                                     error:&error];
    if (!library) {
        NSLog(@"[renderer] shader compile failed: %@", error);
        exit(1);
    }
    return library;
}

- (id<MTLRenderPipelineState>)pipelineWithLibrary:(id<MTLLibrary>)library
                                           vertex:(NSString *)vertexName
                                         fragment:(NSString *)fragmentName
                                            blend:(WFHBlend)blend {
    MTLRenderPipelineDescriptor *desc = [[MTLRenderPipelineDescriptor alloc] init];
    desc.vertexFunction = [library newFunctionWithName:vertexName];
    desc.fragmentFunction = [library newFunctionWithName:fragmentName];
    MTLRenderPipelineColorAttachmentDescriptor *color = desc.colorAttachments[0];
    color.pixelFormat = MTLPixelFormatBGRA8Unorm;
    if (blend != WFHBlendNone) {
        color.blendingEnabled = YES;
        color.sourceRGBBlendFactor = MTLBlendFactorOne;
        color.sourceAlphaBlendFactor = MTLBlendFactorOne;
        if (blend == WFHBlendAdditive) {
            color.destinationRGBBlendFactor = MTLBlendFactorOne;
            color.destinationAlphaBlendFactor = MTLBlendFactorOne;
        } else {
            color.destinationRGBBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
            color.destinationAlphaBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
        }
    }
    NSError *error;
    id<MTLRenderPipelineState> pipe = [_device newRenderPipelineStateWithDescriptor:desc
                                                                              error:&error];
    if (!pipe) {
        NSLog(@"[renderer] pipeline %@/%@ failed: %@", vertexName, fragmentName, error);
        exit(1);
    }
    return pipe;
}

- (void)buildPipelinesWithLibrary:(id<MTLLibrary>)library {
    _particlePipe = [self pipelineWithLibrary:library vertex:@"particle_vertex"
                                     fragment:@"particle_fragment" blend:WFHBlendAdditive];
    _terrainPipe = [self pipelineWithLibrary:library vertex:@"terrain_vertex"
                                    fragment:@"terrain_fragment" blend:WFHBlendAdditive];
    _textPipe = [self pipelineWithLibrary:library vertex:@"text_vertex"
                                 fragment:@"text_fragment" blend:WFHBlendPremultiplied];
    _solidPipe = [self pipelineWithLibrary:library vertex:@"solid_vertex"
                                  fragment:@"solid_fragment" blend:WFHBlendPremultiplied];
    _thresholdPipe = [self pipelineWithLibrary:library vertex:@"fsq_vertex"
                                      fragment:@"post_threshold" blend:WFHBlendNone];
    _blurPipe = [self pipelineWithLibrary:library vertex:@"fsq_vertex"
                                 fragment:@"post_blur" blend:WFHBlendNone];
    _compositePipe = [self pipelineWithLibrary:library vertex:@"fsq_vertex"
                                      fragment:@"post_composite" blend:WFHBlendNone];
}

- (void)buildParticles {
    WFHParticle particles[kParticleCount];
    srand48(42);
    for (NSUInteger i = 0; i < kParticleCount; i++) {
        particles[i] = (WFHParticle){
            .pos = {(float)drand48(), (float)drand48()},
            .size = 1.0f + (float)drand48() * 2.2f,
            .phase = (float)(drand48() * M_PI * 2.0),
            .speed = 0.15f + (float)drand48() * 0.85f,
            .brightness = 0.10f + (float)drand48() * 0.35f,
        };
    }
    _particleBuffer = [_device newBufferWithBytes:particles
                                           length:sizeof(particles)
                                          options:MTLResourceStorageModeShared];
}

#pragma mark - Layout

- (void)primeLayout {
    [self mtkView:_view drawableSizeWillChange:_view.drawableSize];
}

- (void)mtkView:(MTKView *)view drawableSizeWillChange:(CGSize)size {
    if (size.width < 4 || size.height < 4) return;
    _drawableSize = size;
    CGSize bounds = view.bounds.size;
    _scale = bounds.height > 0 ? (float)(size.height / bounds.height) : 2.0f;
    [self rebuildOffscreenTextures];
    [self layoutTerminal];

    NSString *gridInfo = [NSString stringWithFormat:@"MESH %lu×%lu · METAL · %ld FPS",
                          (unsigned long)_mesh.columns, (unsigned long)_mesh.rows,
                          (long)view.preferredFramesPerSecond];
    CGRect termRegionPt = CGRectMake(_termRegionPx.origin.x / _scale,
                                     _termRegionPx.origin.y / _scale,
                                     _termRegionPx.size.width / _scale,
                                     _termRegionPx.size.height / _scale);
    [_layout setViewportWidth:(float)bounds.width
                       height:(float)bounds.height
                        scale:_scale
               terminalRegion:termRegionPt
                    shellName:_session.shellName
                     gridInfo:gridInfo];
    _termNeedsRebuild = YES;
}

- (void)rebuildOffscreenTextures {
    MTLTextureDescriptor *scene =
        [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm
                                                           width:(NSUInteger)_drawableSize.width
                                                          height:(NSUInteger)_drawableSize.height
                                                       mipmapped:NO];
    scene.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead;
    scene.storageMode = MTLStorageModePrivate;
    _sceneTex = [_device newTextureWithDescriptor:scene];

    MTLTextureDescriptor *bloom =
        [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm
                                                           width:MAX((NSUInteger)_drawableSize.width / 4, 1)
                                                          height:MAX((NSUInteger)_drawableSize.height / 4, 1)
                                                       mipmapped:NO];
    bloom.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead;
    bloom.storageMode = MTLStorageModePrivate;
    _bloomA = [_device newTextureWithDescriptor:bloom];
    _bloomB = [_device newTextureWithDescriptor:bloom];
}

- (void)layoutTerminal {
    if (!_session) {
        _termRegionPx = CGRectZero;
        return;
    }
    float fontPx = kTerminalFontPt * _scale;
    float k = fontPx / (float)_atlas.fontPixelSize;
    _termCellW = (float)_atlas.advance * k;
    _termCellH = (float)_atlas.lineHeight * k * kTerminalLineSpacing;

    float widthPt = (float)_drawableSize.width / _scale;
    float heightPt = (float)_drawableSize.height / _scale;
    float maxWidthPx = fminf(widthPt * 0.46f, 900.0f) * _scale;
    float maxHeightPx = heightPt * 0.30f * _scale;
    int cols = (int)(maxWidthPx / _termCellW);
    int rows = (int)(maxHeightPx / _termCellH);
    cols = MAX(40, MIN(cols, 220));
    rows = MAX(10, MIN(rows, 80));
    _termCols = cols;
    _termRows = rows;

    float w = cols * _termCellW;
    float h = rows * _termCellH;
    _termRegionPx = CGRectMake(64.0f * _scale,
                               (float)_drawableSize.height - 72.0f * _scale - h,
                               w, h);
    [_session resizeRows:rows cols:cols];

    TerminalView *tv = _terminalView;
    if (tv) {
        tv.frame = NSMakeRect(64.0, 72.0, w / _scale, h / _scale);
    }
}

#pragma mark - Terminal geometry

- (void)rebuildTerminalGeometryIfNeeded {
    VTermBridge *bridge = _session.bridge;
    BOOL alive = _session.alive;
    if (!bridge.dirty && !_termNeedsRebuild && alive == _lastAliveState) return;
    _termNeedsRebuild = NO;
    _lastAliveState = alive;

    NSMutableData *glyphs = [NSMutableData data];
    NSMutableData *solids = [NSMutableData data];
    float k = (kTerminalFontPt * _scale) / (float)_atlas.fontPixelSize;
    float originX = (float)_termRegionPx.origin.x;
    float originY = (float)_termRegionPx.origin.y;
    float linePad = (_termCellH - (float)_atlas.lineHeight * k) * 0.5f;
    float ascent = (float)_atlas.ascent * k;

    if (alive) {
        const WFHTermCell *cells = [bridge snapshot];
        int rows = MIN(bridge.rows, _termRows);
        int cols = MIN(bridge.cols, _termCols);
        for (int r = 0; r < rows; r++) {
            float cellTop = originY + r * _termCellH;
            float baseline = cellTop + linePad + ascent;
            for (int c = 0; c < cols; c++) {
                const WFHTermCell *cell = &cells[r * bridge.cols + c];
                if (cell->bgGray > 0.02f) {
                    float x0 = originX + c * _termCellW;
                    float w = _termCellW * cell->width;
                    WFHSolidVertex quad[6] = {
                        {{x0, cellTop}, {cell->bgGray, cell->bgGray, cell->bgGray, 0.85f}},
                        {{x0 + w, cellTop}, {cell->bgGray, cell->bgGray, cell->bgGray, 0.85f}},
                        {{x0, cellTop + _termCellH}, {cell->bgGray, cell->bgGray, cell->bgGray, 0.85f}},
                        {{x0 + w, cellTop}, {cell->bgGray, cell->bgGray, cell->bgGray, 0.85f}},
                        {{x0 + w, cellTop + _termCellH}, {cell->bgGray, cell->bgGray, cell->bgGray, 0.85f}},
                        {{x0, cellTop + _termCellH}, {cell->bgGray, cell->bgGray, cell->bgGray, 0.85f}},
                    };
                    [solids appendBytes:quad length:sizeof(quad)];
                }
                if (cell->ch > 0x20) {
                    WFHAppendGlyph(glyphs, _atlas, cell->ch,
                                   originX + c * _termCellW, baseline, k,
                                   cell->fgGray, 0.92f, 0);
                }
            }
        }
    } else {
        NSString *message = @"SHELL EXITED ── CLICK TO RESTART";
        float msgSize = 13.0f * _scale;
        float mk = msgSize / (float)_atlas.fontPixelSize;
        float adv = (float)_atlas.advance * mk;
        float penX = originX + ((float)_termRegionPx.size.width - message.length * adv) * 0.5f;
        float baseline = originY + (float)_termRegionPx.size.height * 0.5f;
        for (NSUInteger i = 0; i < message.length; i++) {
            WFHAppendGlyph(glyphs, _atlas, [message characterAtIndex:i],
                           penX, baseline, mk, 0.70f, 0.9f, 0);
            penX += adv;
        }
    }

    _termTextVertexCount = glyphs.length / sizeof(WFHTextVertex);
    _termTextBuffer = _termTextVertexCount
        ? [_device newBufferWithBytes:glyphs.bytes length:glyphs.length
                              options:MTLResourceStorageModeShared]
        : nil;
    _termSolidVertexCount = solids.length / sizeof(WFHSolidVertex);
    _termSolidBuffer = _termSolidVertexCount
        ? [_device newBufferWithBytes:solids.bytes length:solids.length
                              options:MTLResourceStorageModeShared]
        : nil;
}

/// Per-frame overlay quads: the hairline above the terminal region and the
/// (blinking) underline cursor. Tiny, so passed via setVertexBytes.
- (NSUInteger)buildTerminalOverlay:(WFHSolidVertex *)out time:(float)t {
    if (!_session) return 0;
    NSUInteger n = 0;
    BOOL focused = _terminalView.focused;

    float hy = (float)_termRegionPx.origin.y - 8.0f * _scale;
    float hAlpha = focused ? 0.30f : 0.15f;
    float x0 = (float)_termRegionPx.origin.x;
    float x1 = x0 + (float)_termRegionPx.size.width;
    float hh = _scale;
    WFHSolidVertex line[6] = {
        {{x0, hy}, {0.9f, 0.9f, 0.9f, hAlpha}},
        {{x1, hy}, {0.9f, 0.9f, 0.9f, hAlpha}},
        {{x0, hy + hh}, {0.9f, 0.9f, 0.9f, hAlpha}},
        {{x1, hy}, {0.9f, 0.9f, 0.9f, hAlpha}},
        {{x1, hy + hh}, {0.9f, 0.9f, 0.9f, hAlpha}},
        {{x0, hy + hh}, {0.9f, 0.9f, 0.9f, hAlpha}},
    };
    memcpy(&out[n], line, sizeof(line));
    n += 6;

    VTermBridge *bridge = _session.bridge;
    if (_session.alive && bridge.cursorVisible &&
        bridge.cursorRow < _termRows && bridge.cursorCol < _termCols) {
        float alpha = focused ? 0.45f + 0.30f * sinf(t * 4.0f) : 0.18f;
        float cx = (float)_termRegionPx.origin.x + bridge.cursorCol * _termCellW;
        float cy = (float)_termRegionPx.origin.y + (bridge.cursorRow + 1) * _termCellH -
                   2.5f * _scale;
        float ch = 2.5f * _scale;
        WFHSolidVertex cursor[6] = {
            {{cx, cy}, {0.95f, 0.95f, 0.95f, alpha}},
            {{cx + _termCellW, cy}, {0.95f, 0.95f, 0.95f, alpha}},
            {{cx, cy + ch}, {0.95f, 0.95f, 0.95f, alpha}},
            {{cx + _termCellW, cy}, {0.95f, 0.95f, 0.95f, alpha}},
            {{cx + _termCellW, cy + ch}, {0.95f, 0.95f, 0.95f, alpha}},
            {{cx, cy + ch}, {0.95f, 0.95f, 0.95f, alpha}},
        };
        memcpy(&out[n], cursor, sizeof(cursor));
        n += 6;
    }
    return n;
}

#pragma mark - Drawing

- (void)drawInMTKView:(MTKView *)view {
    if (!_sceneTex) return;
    id<CAMetalDrawable> drawable = view.currentDrawable;
    MTLRenderPassDescriptor *drawablePass = view.currentRenderPassDescriptor;
    if (!drawable || !drawablePass) return;

    double now = CACurrentMediaTime();
    float t = (float)(now - _startTime);
    float pulse = (now - _flashTime) < 6.0
        ? expf(-(float)(now - _flashTime) * 1.7f)
        : 0.0f;

    WFHScreenUniforms su = {
        .viewportPx = {(float)_drawableSize.width, (float)_drawableSize.height},
        .time = t,
        .scale = _scale,
    };

    if (_layout.dirty) {
        NSData *data = [_layout buildAtTime:now - _startTime];
        _hudVertexCount = data.length / sizeof(WFHTextVertex);
        _hudBuffer = _hudVertexCount
            ? [_device newBufferWithBytes:data.bytes length:data.length
                                  options:MTLResourceStorageModeShared]
            : nil;
    }
    if (_session) [self rebuildTerminalGeometryIfNeeded];

    float aspect = (float)(_drawableSize.width / _drawableSize.height);
    matrix_float4x4 proj = perspectiveMatrix(42.0f * (float)M_PI / 180.0f, aspect, 0.1f, 30.0f);
    matrix_float4x4 look = lookAtMatrix((vector_float3){0, 1.02f, 2.45f},
                                        (vector_float3){0, 0.10f, -0.15f},
                                        (vector_float3){0, 1, 0});
    WFHTerrainUniforms tu = {
        .mvp = simd_mul(proj, look),
        .time = t,
        .heightMix = [_mesh heightMixAtTime:now],
        .glowBoost = pulse * 0.5f,
        .pad = 0,
    };

    id<MTLCommandBuffer> cmd = [_queue commandBuffer];

    MTLRenderPassDescriptor *scenePass = [MTLRenderPassDescriptor renderPassDescriptor];
    scenePass.colorAttachments[0].texture = _sceneTex;
    scenePass.colorAttachments[0].loadAction = MTLLoadActionClear;
    scenePass.colorAttachments[0].storeAction = MTLStoreActionStore;
    scenePass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 1);
    id<MTLRenderCommandEncoder> enc = [cmd renderCommandEncoderWithDescriptor:scenePass];

    [enc setRenderPipelineState:_particlePipe];
    [enc setVertexBuffer:_particleBuffer offset:0 atIndex:0];
    [enc setVertexBytes:&su length:sizeof(su) atIndex:1];
    [enc drawPrimitives:MTLPrimitiveTypePoint vertexStart:0 vertexCount:kParticleCount];

    [enc setRenderPipelineState:_terrainPipe];
    [enc setVertexBuffer:_mesh.xzBuffer offset:0 atIndex:0];
    [enc setVertexBuffer:_mesh.prevHeightBuffer offset:0 atIndex:1];
    [enc setVertexBuffer:_mesh.targetHeightBuffer offset:0 atIndex:2];
    [enc setVertexBytes:&tu length:sizeof(tu) atIndex:3];
    [enc drawIndexedPrimitives:MTLPrimitiveTypeLine
                    indexCount:_mesh.indexCount
                     indexType:MTLIndexTypeUInt32
                   indexBuffer:_mesh.indexBuffer
             indexBufferOffset:0];

    if (_session) {
        [enc setRenderPipelineState:_solidPipe];
        [enc setVertexBytes:&su length:sizeof(su) atIndex:1];
        if (_termSolidBuffer) {
            [enc setVertexBuffer:_termSolidBuffer offset:0 atIndex:0];
            [enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0
                    vertexCount:_termSolidVertexCount];
        }
        WFHSolidVertex overlay[12];
        NSUInteger overlayCount = [self buildTerminalOverlay:overlay time:t];
        if (overlayCount) {
            [enc setVertexBytes:overlay length:overlayCount * sizeof(WFHSolidVertex) atIndex:0];
            [enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:overlayCount];
        }
    }

    [enc setRenderPipelineState:_textPipe];
    [enc setFragmentTexture:_atlas.texture atIndex:0];
    [enc setVertexBytes:&su length:sizeof(su) atIndex:1];
    if (_hudBuffer) {
        [enc setVertexBuffer:_hudBuffer offset:0 atIndex:0];
        [enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:_hudVertexCount];
    }
    if (_termTextBuffer) {
        [enc setVertexBuffer:_termTextBuffer offset:0 atIndex:0];
        [enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:_termTextVertexCount];
    }
    [enc endEncoding];

    [self encodePostPass:cmd pipeline:_thresholdPipe target:_bloomA source:_sceneTex
                  source2:nil bytes:NULL length:0];
    vector_float2 dirH = {1.0f / (float)_bloomA.width, 0};
    [self encodePostPass:cmd pipeline:_blurPipe target:_bloomB source:_bloomA
                  source2:nil bytes:&dirH length:sizeof(dirH)];
    vector_float2 dirV = {0, 1.0f / (float)_bloomA.height};
    [self encodePostPass:cmd pipeline:_blurPipe target:_bloomA source:_bloomB
                  source2:nil bytes:&dirV length:sizeof(dirV)];

    float intensity = 0.9f + pulse * 1.6f;
    id<MTLRenderCommandEncoder> comp = [cmd renderCommandEncoderWithDescriptor:drawablePass];
    [comp setRenderPipelineState:_compositePipe];
    [comp setFragmentTexture:_sceneTex atIndex:0];
    [comp setFragmentTexture:_bloomA atIndex:1];
    [comp setFragmentBytes:&intensity length:sizeof(intensity) atIndex:0];
    [comp drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    [comp endEncoding];

    [cmd presentDrawable:drawable];
    [cmd commit];
}

- (void)encodePostPass:(id<MTLCommandBuffer>)cmd
              pipeline:(id<MTLRenderPipelineState>)pipeline
                target:(id<MTLTexture>)target
                source:(id<MTLTexture>)source
               source2:(id<MTLTexture>)source2
                 bytes:(const void *)bytes
                length:(NSUInteger)length {
    MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
    pass.colorAttachments[0].texture = target;
    pass.colorAttachments[0].loadAction = MTLLoadActionDontCare;
    pass.colorAttachments[0].storeAction = MTLStoreActionStore;
    id<MTLRenderCommandEncoder> enc = [cmd renderCommandEncoderWithDescriptor:pass];
    [enc setRenderPipelineState:pipeline];
    [enc setFragmentTexture:source atIndex:0];
    if (source2) [enc setFragmentTexture:source2 atIndex:1];
    if (bytes) [enc setFragmentBytes:bytes length:length atIndex:0];
    [enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    [enc endEncoding];
}

@end
