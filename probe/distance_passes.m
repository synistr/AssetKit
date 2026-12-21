#import <Metal/Metal.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
@interface NSObject (ObserveRB)
- (id)initWithDevice:(id)device;
- (id)device;
@end
@interface ViewDevice:NSProxy {
 id base;
 int level;
 id<MTLCommandBuffer> cmd;
 id<MTLTexture> texOut;
 id<MTLBuffer> vertexData;
}
+(id)view:(id)device stage:(int)stage;
@end
static NSString *capturePath;
static NSMutableArray *snapshots;
static int snapCount;
static void takeSnapshot(id<MTLCommandBuffer> cb,id<MTLTexture> tex) {
    if(!tex||!cb||tex.storageMode==MTLStorageModeMemoryless||snapCount>48)return;
    unsigned long w=tex.width,h=tex.height,f=tex.pixelFormat;
    unsigned bytes=f==115?8:f==65?4:f==25?2:f==80?4:f==10?1:0;
    if(!bytes||w<24||h<24)return;

    if(tex.sampleCount!=1) return;
    if(w>1026)w=1026;
    if(h>1026)h=1026;
    unsigned long pitch=(w*bytes+255)&~255UL;
    id<MTLBuffer> data=[cb.device newBufferWithLength:pitch*h options:MTLResourceStorageModeShared];
    id<MTLBlitCommandEncoder> e=[cb blitCommandEncoder];
    if(!e)return;
    [e copyFromTexture:tex sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0,0,0) sourceSize:MTLSizeMake(w,h,1) toBuffer:data destinationOffset:0 destinationBytesPerRow:pitch destinationBytesPerImage:pitch*h];
    [e endEncoding];
    NSString *n=[NSString stringWithFormat:@"stage-%02d-%lu-%lu-%lu.raw",snapCount++,w,h,f];
    printf("SNAP %s\n",n.UTF8String);
    if(!snapshots)snapshots=[NSMutableArray array];
    [snapshots addObject:@[n,data,@(w*bytes),@(pitch),@(h),cb]];
}
static void saveShots(void) {
    for(NSArray *s in snapshots) {
        id<MTLBuffer> data=s[1];
        id<MTLCommandBuffer> cb=s[5];
        [cb waitUntilCompleted];
        if(cb.error){puts(cb.error.description.UTF8String);continue;}
        FILE *f=fopen([[capturePath stringByAppendingPathComponent:s[0]] fileSystemRepresentation],"wb");
        unsigned long bytes=[s[2] unsignedLongValue],pitch=[s[3] unsignedLongValue],h=[s[4] unsignedLongValue];
        if(f) {for(unsigned long k=0;k<h;k++)fwrite((char*)data.contents+k*pitch,1,bytes,f);fclose(f);}
    }
    [snapshots removeAllObjects];
}
static void observeKernel(const void *src,NSUInteger bytes) {
    if(!src||bytes<39*sizeof(float))return;
    const float *v=src;
    if(v[11]!=0.5f||v[12]!=0.5f||!(v[31]>0&&v[31]<.5f))return;
    float total=0;
    for(int i=0;i<8;i++){
        if(!(v[31+i]>=0&&v[31+i]<0.5f))return;
        total+=v[31+i];
    }
    if(fabsf(total-.5f)>.001f)return;
    printf("FILTER %d %.9g %.9g",snapCount,v[13],v[14]);
    for(int i=0;i<8;i++)if(v[31+i]>0)
        printf(" %.9g %.9g %.9g",v[15+2*i],v[16+2*i],v[31+i]);
    printf("\n");
}
// Record the geometry and sampling transform for image draws. Only
// include the numeric coefficient arrays, excluding unused buffer slots.
static void observeImage(const void *src,NSUInteger bytes){
    if (!src || bytes < 33*sizeof(float)) return;
    const float *v=src;
    if (!(v[0]>0 && v[3]<0 && v[1]==0 && v[2]==0 && v[21]!=0 && v[24]!=0 &&
          v[22]==0 && v[23]==0 && v[29]>=.5f && v[30]>=.5f &&
          v[31]>v[29] && v[32]>v[30] && v[31]<4096 && v[32]<4096)) return;
    printf("IMAGE_PARAMS %d",snapCount);
    for (int j=0;j<6;j++) printf(" %.9g",v[j]);
    for (int j=21;j<27;j++) printf(" %.9g",v[j]);
    for (int j=29;j<33;j++) printf(" %.9g",v[j]);
    printf("\n");
}
static void observeRect(const void *src, NSUInteger bytes) {
    if (!src || bytes < 6*sizeof(float)) return;
    const float *v=src;
    if (!(v[0]>0 && v[0]<16 && v[3]<0 && v[3]>-16 && v[1]==0 && v[2]==0 &&
          fabsf(v[4])<16 && fabsf(v[5])<16)) return;
    printf("GEOMETRY %d %.9g %.9g %.9g %.9g\n",snapCount,v[0],v[3],v[4],v[5]);
}
@implementation ViewDevice
+ (id)view:(id)d stage:(int)s{
 ViewDevice *o=[ViewDevice alloc];
 o->base=d;
 o->level=s;
 return o;
}
- (IMP)methodForSelector:(SEL)sel {return class_getMethodImplementation([ViewDevice class],sel);}
- (NSMethodSignature *)methodSignatureForSelector:(SEL)sel{return [base methodSignatureForSelector:sel];}
- (BOOL)respondsToSelector:(SEL)sel{return [base respondsToSelector:sel];}
- (BOOL)conformsToProtocol:(Protocol *)p{return [base conformsToProtocol:p];}
- (void)forwardInvocation:(NSInvocation *)inv {
 NSString *key=NSStringFromSelector(inv.selector);
 int l=level;

 if(l==3 && ([key isEqualToString:@"setVertexBuffer:offset:atIndex:"] ||
             [key isEqualToString:@"setVertexBufferOffset:atIndex:"])) {
    BOOL full=[key isEqualToString:@"setVertexBuffer:offset:atIndex:"];
    NSUInteger offset=0,index=0;
    [inv getArgument:&offset atIndex:full?3:2];
    [inv getArgument:&index atIndex:full?4:3];
    if(!index){
        if(full){
            __unsafe_unretained id<MTLBuffer> buf=nil;
            [inv getArgument:&buf atIndex:2];
            vertexData=buf;
        }
        if(vertexData && vertexData.storageMode!=MTLStorageModePrivate && vertexData.contents && offset<=vertexData.length)
            observeRect((const char*)vertexData.contents+offset,vertexData.length-offset);
    }
 }
 if(l==3 && [key isEqualToString:@"setVertexBytes:length:atIndex:"]){
    const void *buf; NSUInteger bytes,index;
    [inv getArgument:&buf atIndex:2];[inv getArgument:&bytes atIndex:3];[inv getArgument:&index atIndex:4];
    if(!index) {vertexData=nil;observeRect(buf,bytes);}
 }

 if(l==3&&[key isEqualToString:@"setViewport:"]) {
    MTLViewport v;
    [inv getArgument:&v atIndex:2];
    printf("VIEWPORT %d %.9g %.9g %.9g %.9g\n",snapCount,v.originX,v.originY,v.width,v.height);
 }
 if(l==3&&[key isEqualToString:@"setFragmentBuffer:offset:atIndex:"]){
    __unsafe_unretained id<MTLBuffer> buf=nil;
    NSUInteger offset=0,index=0;
    [inv getArgument:&buf atIndex:2];[inv getArgument:&offset atIndex:3];[inv getArgument:&index atIndex:4];
    if(!index&&buf&&buf.storageMode!=MTLStorageModePrivate&&buf.contents&&offset<=buf.length){
        observeImage((const char*)buf.contents+offset,buf.length-offset);
        observeKernel((const char*)buf.contents+offset,buf.length-offset);
    }
 }
 if(l==3&&[key isEqualToString:@"setFragmentBytes:length:atIndex:"]){
    const void *buf; NSUInteger bytes,index;
    [inv getArgument:&buf atIndex:2];[inv getArgument:&bytes atIndex:3];[inv getArgument:&index atIndex:4];
    if(!index){observeImage(buf,bytes);observeKernel(buf,bytes);}
 }
 [inv invokeWithTarget:base];
 if(l==3 && [key isEqualToString:@"endEncoding"]) {
    if(texOut)takeSnapshot(cmd,texOut);
    cmd=nil;texOut=nil;vertexData=nil;
 }
 BOOL wrap=(l==0 && [key containsString:@"newCommandQueue"])||
           (l==1 && [key hasPrefix:@"commandBuffer"])||
           (l==2 && [key hasPrefix:@"renderCommandEncoderWithDescriptor:"]);
 if(wrap){
  __unsafe_unretained id out;
  [inv getReturnValue:&out];
  if(out){
    id prox=[ViewDevice view:out stage:l+1];
    if(l==2) {
     __unsafe_unretained MTLRenderPassDescriptor *pass;
     [inv getArgument:&pass atIndex:2];
     ((ViewDevice *)prox)->cmd=base;
     ((ViewDevice *)prox)->texOut=pass.colorAttachments[0].texture;
    }
    if(l==0){CFBridgingRetain(prox);CFBridgingRelease((__bridge void *)out);}
    [inv setReturnValue:&prox];
  }
 }
}
@end
static id measuredDevice(id base,NSString *path) {
 capturePath=path;
 id trace=[ViewDevice view:[base device] stage:0];
 return [[NSClassFromString(@"RBDevice") alloc] initWithDevice:trace];
}

static id myDevice;
static id drawShared(id self,SEL sel) {return myDevice;}
static void deviceProbe(NSString *dir){
  Class cls=NSClassFromString(@"RBDevice");
  SEL sel=NSSelectorFromString(@"sharedDefaultDevice");
  Method me=class_getClassMethod(cls,sel);
  id d=((id(*)(id,SEL))method_getImplementation(me))(cls,sel);
  id<MTLDevice> gpu=[d device];
  printf("DEVICE %s\n",gpu.name.UTF8String);
  myDevice=measuredDevice(d,dir);
  method_setImplementation(me,(IMP)drawShared);
}
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <ImageIO/ImageIO.h>
#import <dlfcn.h>
#import <objc/runtime.h>
#include <stdio.h>
@interface NSObject (CatalogAK)
- (id)initWithName:(NSString *)name withSize:(CGSize)size atScale:(double)scale;
- (void)setAppearance:(NSString *)appearance;
- (void)setCGColor:(CGColorRef)color;
- (void)addLayer:(id)layer;
- (id)initWithURL:(NSURL *)url error:(NSError **)error;
- (id)iconLayerStackWithName:(NSString *)name scaleFactor:(double)scale deviceIdiom:(NSInteger)idiom deviceSubtype:(NSUInteger)type displayGamut:(NSUInteger)gamut appearanceName:(NSString *)appearance locale:(id)locale;
- (id)defaultIconLayerStack;
- (id)finalizedIconWithDescriptor:(id)d error:(NSError **)error;
- (id)initWithSize:(CGSize)s scale:(NSInteger)scale deviceClass:(NSInteger)deviceClass appearance:(NSUInteger)appearance renderingMode:(id)mode;
- (void)setDesignGeneration:(NSInteger)generation;
- (CGImageRef)renderedLegacyCompatibleIconWithConfiguration:(id)config forDeviceClass:(NSInteger)deviceClass maskToIconShape:(BOOL)mask;
+ (id)color;
+ (id)tintWithRed:(double)r green:(double)g blue:(double)b alpha:(double)a;
@end
int main(int argc,char **argv){
 @autoreleasepool {
  setbuf(stdout,NULL);
  NSString *path=@(argv[1]);
  NSString *frameworks=argc>2?@(argv[2]):@"/System/Library/PrivateFrameworks";
  for(NSString *name in @[@"CoreUI",@"IconRendering",@"RenderBox"]) {
    NSString *library=[frameworks stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.framework/%@",name,name]];
    if(!dlopen(library.fileSystemRepresentation,RTLD_NOW|RTLD_LOCAL)){puts(dlerror());return 2;}
  }
  printf("catalog at %s\n",[[[NSBundle bundleForClass:NSClassFromString(@"CUICatalog")] bundlePath] UTF8String]);
  deviceProbe(path);
  NSString *manifest=[NSString stringWithContentsOfFile:[path stringByAppendingPathComponent:@"input.bin"] encoding:NSUTF8StringEncoding error:NULL];
  for(NSString *line in [manifest componentsSeparatedByString:@"\n"])@autoreleasepool {
    if(!line.length)continue;
    NSArray *parts=[line componentsSeparatedByString:@" "];
    NSString *base=parts[0],*name=parts[1],*number=parts[2];
    int app=[number intValue];
    printf("PREFIX %s %s %d\n",base.UTF8String,name.UTF8String,app);
    NSString *appearance=@[@"UIAppearanceLight",@"UIAppearanceDark",@"ISAppearanceTintable"][app];
    NSURL *url=[NSURL fileURLWithPath:[path stringByAppendingPathComponent:[base stringByAppendingPathExtension:@"car"]]];
    NSError *err=nil;
    id cat=[[NSClassFromString(@"CUICatalog") alloc] initWithURL:url error:&err];
    if(!cat) {printf("catalog error %s\n",err.description.UTF8String);continue;}
    id stack=[cat iconLayerStackWithName:name scaleFactor:1 deviceIdiom:1 deviceSubtype:0 displayGamut:1 appearanceName:appearance locale:nil];
    if(!stack){printf("no stack %s\n",name.UTF8String);continue;}
    Class modeCls=NSClassFromString(@"ICRRenderingMode");
    id mode=app==2 ? [modeCls tintWithRed:1 green:1 blue:1 alpha:1] : [modeCls color];
    id desc=[[NSClassFromString(@"ICRFinalizationDescriptor") alloc] initWithSize:CGSizeMake(1024,1024) scale:1 deviceClass:1 appearance:(app>0) renderingMode:mode];
    [desc setDesignGeneration:1];
    id fi=[stack finalizedIconWithDescriptor:desc error:&err];
    if(!fi) {printf("finalization error %s\n",err.description.UTF8String);continue;}
    CGImageRef image=[fi renderedLegacyCompatibleIconWithConfiguration:[NSClassFromString(@"ICRGlobalConfiguration") new] forDeviceClass:1 maskToIconShape:NO];
    if(!image){puts("image nil");continue;}

    saveShots();
    printf("DONE %d\n",snapCount);
    if(!snapCount)return 5;
  }
 }
}
