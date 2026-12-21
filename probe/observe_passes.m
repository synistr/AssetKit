#import <Accelerate/Accelerate.h>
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
static NSString *prefix;
static CGImageRef (*drawOriginal)(id,SEL,CGRect,NSDictionary*,void(^)(id));
static unsigned int serial;
static void captureImage(CGImageRef image,NSString *filename){
 if(!image)return;
 NSData *data=CFBridgingRelease(CGDataProviderCopyData(CGImageGetDataProvider(image)));
 printf("output %s size %zu %zu bits %zu %zu row %zu info %x cs %s\n",filename.lastPathComponent.UTF8String,CGImageGetWidth(image),CGImageGetHeight(image),CGImageGetBitsPerComponent(image),CGImageGetBitsPerPixel(image),CGImageGetBytesPerRow(image),CGImageGetBitmapInfo(image),[(__bridge NSString*)CGColorSpaceGetName(CGImageGetColorSpace(image)) UTF8String]);
 [data writeToFile:filename atomically:NO];
}
static CGImageRef observeDraw(id self,SEL sel,CGRect r,NSDictionary *options,void(^renderer)(id)){
 NSString *file=[prefix stringByAppendingFormat:@"-image%u.raw",serial++];
 printf("draw %s at %.8g %.8g options %s\n",file.lastPathComponent.UTF8String,r.origin.x,r.origin.y,options.description.UTF8String);
 CGImageRef image=drawOriginal(self,sel,r,options,renderer);
 captureImage(image,file);
 return image;
}
static void setup(){
 Method entry=class_getInstanceMethod(NSClassFromString(@"RBDevice"),NSSelectorFromString(@"renderImageInRect:options:renderer:"));
 if(entry)drawOriginal=(void*)method_setImplementation(entry,(IMP)observeDraw);
}
#import <Metal/Metal.h>
@interface NSObject(ObserveTextures)
- (id<MTLTexture>)texture;
- (void)finish;
@end
static NSMutableArray *passes;
static void (*drawList)(id,SEL,id,unsigned);
static void recordDraw(id self,SEL sel,id list,unsigned flags) {
 drawList(self,sel,list,flags);
 id<MTLTexture> tex=[self texture];
 if(tex) [passes addObject:tex];
}
static void observeTextures() {
 passes=[NSMutableArray array];
 Method entry=class_getInstanceMethod(NSClassFromString(@"RBDrawable"),NSSelectorFromString(@"renderDisplayList:flags:"));
 if(entry)drawList=(void *)method_setImplementation(entry,(IMP)recordDraw);
}
static void exportTextures(NSString *prefix) {
 unsigned i=0;
 for(id<MTLTexture> texture in passes){
  unsigned long w=texture.width,h=texture.height,f=texture.pixelFormat;
  printf("texture %u size %ld %ld format %ld\n",i,w,h,f);
  unsigned long stride=0;
  switch(f){
  case MTLPixelFormatRG8Unorm:case MTLPixelFormatR16Float:stride=2;break;
  case MTLPixelFormatR8Unorm:stride=1;break;
  case MTLPixelFormatRGBA8Unorm:case MTLPixelFormatBGRA8Unorm:case MTLPixelFormatRG16Float:case MTLPixelFormatR32Float:case MTLPixelFormatRGBA8Snorm:stride=4;break;
  case MTLPixelFormatRGBA16Float:case MTLPixelFormatRGBA16Unorm:case MTLPixelFormatRGBA16Snorm:stride=8;break;
  case MTLPixelFormatRGBA32Float:stride=16;break;
  default:continue;
  }
  NSUInteger bpr=(stride*w+255)&~255UL;
  id<MTLDevice> device=texture.device;
  id<MTLCommandQueue> queue=[device newCommandQueue];
  id<MTLBuffer> data=[device newBufferWithLength:bpr*h options:MTLResourceStorageModeShared];
  id<MTLCommandBuffer> cb=[queue commandBuffer];
  id<MTLBlitCommandEncoder> enc=[cb blitCommandEncoder];
  [enc copyFromTexture:texture sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0,0,0) sourceSize:MTLSizeMake(w,h,1) toBuffer:data destinationOffset:0 destinationBytesPerRow:bpr destinationBytesPerImage:bpr*h];
  [enc endEncoding];[cb commit];[cb waitUntilCompleted];
  if(cb.error){puts(cb.error.description.UTF8String);continue;}
  NSString *url=[prefix stringByAppendingFormat:@"-texture%u-%lux%lu-%lu.raw",i++,w,h,f];
  FILE *fp=fopen(url.fileSystemRepresentation,"wb");
  if(fp){ for(unsigned y=0;y<h;y++)fwrite((unsigned char*)data.contents+y*bpr,1,w*stride,fp);fclose(fp);}
 }
 [passes removeAllObjects];
}
int main(int argc,char **argv){
 @autoreleasepool {
  setbuf(stdout,NULL);
  setenv("RB_XML_RECORDER","2",1);
  NSString *path=@(argv[1]);
  NSString *frameworks=argc>2?@(argv[2]):@"/System/Library/PrivateFrameworks";
  for(NSString *name in @[@"CoreUI",@"IconRendering",@"RenderBox"]) {
    NSString *library=[frameworks stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.framework/%@",name,name]];
    if(!dlopen(library.fileSystemRepresentation,RTLD_NOW|RTLD_LOCAL)){puts(dlerror());return 2;}
  }
  printf("catalog at %s\n",[[[NSBundle bundleForClass:NSClassFromString(@"CUICatalog")] bundlePath] UTF8String]);
  setup();
  observeTextures();
  NSString *manifest=[NSString stringWithContentsOfFile:[path stringByAppendingPathComponent:@"input.bin"] encoding:NSUTF8StringEncoding error:NULL];
  for(NSString *line in [manifest componentsSeparatedByString:@"\n"])@autoreleasepool {
    if(!line.length)continue;
    NSArray *parts=[line componentsSeparatedByString:@" "];
    NSString *base=parts[0],*name=parts[1],*number=parts[2];
    int app=[number intValue];
    prefix=[path stringByAppendingPathComponent:[NSString stringWithFormat:@"%@-%@",base,number]];serial=0;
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
    exportTextures(prefix);
    NSData *raw=CFBridgingRelease(CGDataProviderCopyData(CGImageGetDataProvider(image)));
    NSString *filename=[path stringByAppendingPathComponent:[NSString stringWithFormat:@"%@-%@.raw",base,number]];
    [raw writeToFile:filename atomically:NO];
    printf("DONE %lu %zu %d\n",raw.length,CGImageGetWidth(image),(int)CGImageGetBitmapInfo(image));
  }
 }
}
