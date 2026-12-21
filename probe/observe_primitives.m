#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <dlfcn.h>
#import <math.h>
typedef struct {float r,g,b,a;} Quad;
@interface NSObject(Test)
+ (id)sharedDefaultDevice;
- (CGImageRef)renderImageInRect:(CGRect)r options:(NSDictionary *)opt renderer:(void (^)(id))renderer;
- (void)setColor:(Quad)c colorSpace:(int)space;
- (void)setConicGradientCenter:(CGPoint)center angle:(double)angle stopCount:(long)count colors:(const Quad*)colors colorSpace:(int)space locations:(const double*)locations flags:(unsigned)flags;
- (void)setAxialGradientStartPoint:(CGPoint)p endPoint:(CGPoint)q stopCount:(long)count colors:(const Quad*)colors colorSpace:(int)space locations:(const double*)locations flags:(unsigned)flags;
- (void)setRenderingMode:(unsigned)m;
- (void)setRenderingModeArgument:(double)a;
- (void)setRoundedRect:(CGRect)r cornerRadius:(double)radius cornerStyle:(int)style;
- (void)setStrokedRoundedRect:(CGRect)r cornerRadius:(double)radius cornerStyle:(int)style lineWidth:(double)w;
- (void)setRect:(CGRect)r;
- (void)drawShape:(id)shape fill:(id)fill alpha:(float)a blendMode:(int)blend;
- (void)beginLayer;
- (void)clipLayerWithAlpha:(float)a mode:(int)mode;
- (void)drawLayerWithAlpha:(float)a blendMode:(int)blend;
- (void)save;
- (void)restore;
- (void)addAlphaGradientFilterWithStopCount:(long)count colors:(Quad*)colors colorSpace:(int)cs locations:(const double*)locations flags:(unsigned)flags;
- (void)addColorMatrixFilterWithArray:(float *)mat;
- (void)setDefaultColorSpace:(int)cs;
- (void)setProfile:(unsigned)profile;
@end
static CGRect rect={{0,0},{1024,1024}};
static int style=1;
static void draw(id d, int mode, int grad, float opacity) {
 id s=[NSClassFromString(@"RBShape") new], fill=[NSClassFromString(@"RBFill") new];
 if(mode==0 || mode==1) {
  [s setRoundedRect:rect cornerRadius:230.4 cornerStyle:style];
  if(mode) { [s setRenderingMode:(unsigned)2]; [s setRenderingModeArgument:22]; }
 }else if(mode==4) [s setRect:rect];
 else [s setStrokedRoundedRect:rect cornerRadius:230.4 cornerStyle:style lineWidth:mode==2?44:8./3];
 if(!grad) [fill setColor:(Quad){1,1,1,1} colorSpace:3];
 else if(grad==4) {
  Quad colors[2]={{0,0,0,1},{0,0,0,1}};
  [fill setAxialGradientStartPoint:CGPointMake(0,102.4) endPoint:CGPointMake(0,921.6) stopCount:2 colors:colors colorSpace:3 locations:NULL flags:0];
 }else {
  Quad colors[257]; double loc[257];
  int stops=grad==3?2:257;
  double m=grad==1?225:45, t=cos((grad==1?78:65)*M_PI/180.);
  for(int j=0;j<stops;j++) {
   double u=(double)j/(stops-1), a=fmax(0,(cos(2*M_PI*u-m*M_PI/180)-t)/(1-t));
   colors[j]=(Quad){1,1,1,grad==3?u:grad==5?1:a};
   loc[j]=u;
  }
  [fill setConicGradientCenter:CGPointMake(512,512) angle:0 stopCount:stops colors:colors colorSpace:3 locations:loc flags:grad==3?0:0x400];
 }
 [d drawShape:s fill:fill alpha:opacity blendMode:0];
}
static void band(id d,int grad,float a,int map) {
 [d save];
 if(map) {
  float c=grad!=5?1.1:1;
  Quad colors[65]; for (int j=0;j<65;j++)colors[j]=(Quad){c,c,c,j/64.0f};
  [d addAlphaGradientFilterWithStopCount:65 colors:colors colorSpace:3 locations:NULL flags:0];
 }
 [d beginLayer];
 [d beginLayer];
 float mat[20]={0};mat[18]=1;
 [d addColorMatrixFilterWithArray:mat];
 draw(d,1,0,1);
 [d clipLayerWithAlpha:1 mode:1];
 draw(d,2,grad,1);
 [d drawLayerWithAlpha:a blendMode:0];
 [d restore];
}
@interface NSObject(PathProbe)
- (void)setPath:(CGPathRef)p;
- (void)addColorMonochromeFilterWithAmount:(float)amt color:(Quad)c bias:(float)bias;
- (void)addBlurFilterWithRadius:(double)rad;
- (void)addAlphaMultiplyFilterWithColor:(Quad)c colorSpace:(int)space flags:(unsigned)flags;
- (void)addDistanceFilterWithZeroDistance:(double)a oneDistance:(double)b scale:(double)s flags:(unsigned)flags;
- (void)translateByX:(double)x Y:(double)y;
- (void)clipToRect:(CGRect)r;
- (void)clipRect:(CGRect)r;
- (void)setInfinite;
@end
static CGRect crop={{212,212},{600,600}};
static CGPathRef ellipse(int mode) {
 if(mode==0)return CGPathCreateWithEllipseInRect(crop,NULL);
 if(mode==3)return CGPathCreateWithRect(crop,NULL);
 CGMutablePathRef p=CGPathCreateMutable();
 double h=mode==1?300*(4./3)*(sqrt(2)-1):165.685;
 CGPathMoveToPoint(p,NULL,812,512);
 CGPathAddCurveToPoint(p,NULL,812,512+h,512+h,812,512,812);
 CGPathAddCurveToPoint(p,NULL,512-h,812,212,512+h,212,512);
 CGPathAddCurveToPoint(p,NULL,212,512-h,512-h,212,512,212);
 CGPathAddCurveToPoint(p,NULL,512+h,212,812,512-h,812,512);
 CGPathCloseSubpath(p);
 return p;
}
static void pathdraw(id d,int k,Quad c,int space) {
 id s=[NSClassFromString(@"RBShape") new],fill=[NSClassFromString(@"RBFill") new];
 if(k<4) {CGPathRef path=ellipse(k);[s setPath:path];CGPathRelease(path);}
 else [s setRect:crop];
 [fill setColor:c colorSpace:space];
 [d drawShape:s fill:fill alpha:1 blendMode:0];
}
static void pathprobe(id d,int num) {
 if(num<4){pathdraw(d,num,(Quad){1,1,1,1},1);return;}
 if(num==4||num==5||num==6){
   if(num==6)draw(d,4,4,1);
   [d save];
   if(num==5)[d addColorMonochromeFilterWithAmount:1 color:(Quad){1,1,1,1} bias:0];
   [d beginLayer];
   [d beginLayer];
   pathdraw(d,0,(Quad){1,1,1,1},1);
   [d clipLayerWithAlpha:1 mode:0];
   pathdraw(d,4,(Quad){.3,.3,.3,1},3);
   [d drawLayerWithAlpha:1 blendMode:0];
   [d restore];return;
 }
 if(num==7||num==8||num==9) {
   [d save]; [d addBlurFilterWithRadius:22.4];
   [d beginLayer];
   pathdraw(d,num==7?0:3,(Quad){1,1,1,num==9?.5:1},1);
   [d drawLayerWithAlpha:1 blendMode:0];
   [d restore];return;
 }
 if(num==10||num==11){
   if(num==11)[d addColorMonochromeFilterWithAmount:1 color:(Quad){1,1,1,1} bias:0];
   [d beginLayer];
   for(int i=0;i<1024;i++) {
    id s=[NSClassFromString(@"RBShape") new],fill=[NSClassFromString(@"RBFill") new];
    float q=i/1023.f;
    [s setRect:CGRectMake(i,0,1,256)];
    [fill setColor:(Quad){q,q,q,1} colorSpace:1];
    [d drawShape:s fill:fill alpha:1 blendMode:0];
    [s setRect:CGRectMake(i,256,1,256)];
    [fill setColor:(Quad){q,q,q,1} colorSpace:3];
    [d drawShape:s fill:fill alpha:1 blendMode:0];
    [s setRect:CGRectMake(i,512,1,256)];
    [fill setColor:(Quad){q,1-q,.5,1} colorSpace:3];
    [d drawShape:s fill:fill alpha:1 blendMode:0];
    [s setRect:CGRectMake(i,768,1,256)];
    [fill setColor:(Quad){q,.5,1-q,(i%127)/126.f} colorSpace:1];
    [d drawShape:s fill:fill alpha:1 blendMode:0];
   }
   [d drawLayerWithAlpha:1 blendMode:0];return;
 }
 if(num==12||num==13||num==14) {
   if(num==14)[d addColorMonochromeFilterWithAmount:1 color:(Quad){1,1,1,1} bias:0];
   [d beginLayer];
   Quad colors[2]={{.999512f,.0189667f,-2.86698e-05f,1},{.00143909f,.94873f,7.77841e-05f,num==12?1:.5f}};
   id s=[NSClassFromString(@"RBShape") new],fill=[NSClassFromString(@"RBFill") new];
   [s setRect:rect];
   [fill setAxialGradientStartPoint:CGPointMake(0,0) endPoint:CGPointMake(1024,0) stopCount:2 colors:colors colorSpace:2 locations:NULL flags:0];
   [d drawShape:s fill:fill alpha:1 blendMode:0];
   [d drawLayerWithAlpha:1 blendMode:0];return;
 }
}
static void render(id d,int mode) {
 if(mode>=31){pathprobe(d,mode-31);return;}
 if(mode<=3)draw(d,mode,0,1);
 if(mode>=4&&mode<=6)draw(d,4,mode-3,1);
 if(mode==7)band(d,0,1,0);
 if(mode==8)band(d,1,1,0);
 if(mode==9)band(d,1,.6,0);
 if(mode==10)band(d,1,.6,1);
 if(mode==11)band(d,5,.08,1);
 if(mode==12)draw(d,3,0,.15);
 if(mode==15)band(d,2,.4,1);
 if(mode==16)band(d,1,.4,1);
 if(mode==17)band(d,2,.25,1);
 if(mode==18)band(d,5,.05,1);
 if(mode==19)draw(d,3,0,.12);
 if(mode==20)draw(d,4,4,1);
 if(mode==21)band(d,5,1,1);
 if(mode==22)band(d,2,1,0);
 if(mode==23)band(d,1,1,1);
 if(mode==24||mode==25||mode==26)draw(d,2,mode-23,1);
 if(mode==27||mode==28||mode==29) {
  [d beginLayer];
  [d beginLayer];
  float mat[20]={0};mat[18]=1;
  [d addColorMatrixFilterWithArray:mat];
  draw(d,1,0,1);
  [d clipLayerWithAlpha:1 mode:1];
  draw(d,mode==27?4:2,mode==29?3:0,1);
  [d drawLayerWithAlpha:1 blendMode:0];
 }
 if(mode==30){
  [d beginLayer];
  draw(d,4,4,1);
  band(d,1,.4,1);
  band(d,2,.25,1);
  band(d,5,.05,1);
  draw(d,3,0,.15);
  [d drawLayerWithAlpha:1 blendMode:0];
 }
 if(mode==13||mode==14) {
  if(mode==14)draw(d,4,4,1);
  [d beginLayer];
  band(d,1,.6,1);
  band(d,2,.4,1);
  band(d,5,.08,1);
  draw(d,3,0,.15);
  [d drawLayerWithAlpha:1 blendMode:0];
 }
}
static id key(void *lib,const char *name) {
 void *p=dlsym(lib,name);
 return p?*(__unsafe_unretained id *)p:@(name);
}
int main(int argc,char **argv){
 @autoreleasepool {
  setbuf(stdout,NULL);
  if(argc>7||getenv("REC"))setenv("RB_XML_RECORDER","2",1);
  const char *framework=getenv("PROBE_RENDERBOX");
  void *lib=dlopen(framework?framework:"/System/Library/PrivateFrameworks/RenderBox.framework/RenderBox",RTLD_NOW|RTLD_LOCAL);
  if(!lib){puts(dlerror());return 2;}
  id device=[NSClassFromString(@"RBDevice") sharedDefaultDevice];
  if(!device){puts("No RBDevice");return 3;}
  printf("Device %s\n",[[device description] UTF8String]);
  Dl_info info;
  if(dladdr((void *)[device methodForSelector:@selector(renderImageInRect:options:renderer:)],&info))
    printf("Rendering with %s\n",info.dli_fname);
  int cm=argc>2?atoi(argv[2]):14,cs=argc>3?atoi(argv[3]):1;
  if(argc>4)style=atoi(argv[4]);
  NSDictionary *opts=@{key(lib,"RBImageRendererColorMode"):@(cm), key(lib,"RBImageRendererColorSpace"):@(cs),key(lib,"RBImageRendererPreferNativeFloatComponents"):@YES,key(lib,"RBImageRendererSynchronousRendering"):@YES};
  printf("options %s\n",opts.description.UTF8String);
  for(int i=argc>5?atoi(argv[5]):0;i<=(argc>6?atoi(argv[6]):23);i++)@autoreleasepool{
   CGImageRef image=[device renderImageInRect:rect options:opts renderer:^(id d){
    render(d,i);
   }];
   if(!image){puts("nil");return 4;}
   NSData *raw=CFBridgingRelease(CGDataProviderCopyData(CGImageGetDataProvider(image)));
   printf("mode %d size %zu×%zu info %x bytes %zu cs %s\n", i,CGImageGetWidth(image),CGImageGetHeight(image),(int)CGImageGetBitmapInfo(image),CGImageGetBytesPerRow(image),[(__bridge NSString*)CGColorSpaceGetName(CGImageGetColorSpace(image)) UTF8String]);
   NSString *p=[@(argv[1]) stringByAppendingPathComponent:[NSString stringWithFormat:@"rb%d.raw",i]];
   [raw writeToFile:p atomically:NO];
   CGImageRelease(image);
  }
 }
}
