#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <stdio.h>

typedef int(*cb_ii)(int,int);
typedef double(*cb_ff)(double,double);
typedef int(*cb_v)(void);
typedef int(*cb_i)(int);
typedef const char*(*cb_s)(void);
typedef int(*cmp_t)(int,int);

int pascak_invoke_ii(int a,int b,cb_ii cb){return cb(a,b);}
double pascak_invoke_ff(double a,double b,cb_ff cb){return cb(a,b);}
int pascak_invoke_void(cb_v cb){return cb();}
int pascak_invoke3(int x,cb_i cb){int r=x;r=cb(r);r=cb(r);r=cb(r);return r;}
int pascak_invoke_strlen(cb_s cb){const char*s=cb();return(int)strlen(s);}

int pascak_add4(int a,int b,int c,int d){return a+b+c+d;}
double pascak_avg3(double a,double b,double c){return(a+b+c)/3.0;}
int pascak_double_to_int(double x){return(int)x;}
double pascak_int_to_double(int x){return(double)x;}

void*pascak_alloc(int64_t sz){return malloc((size_t)sz);}
void pascak_free(void*p){free(p);}
void*pascak_realloc(void*p,int64_t sz){return realloc(p,(size_t)sz);}

static int g_stored=0;
void pascak_store(int v){g_stored=v;}
int pascak_retrieve(void){return g_stored;}

int pascak_strlen(const char*s){return s?(int)strlen(s):0;}
int pascak_strcmp(const char*a,const char*b){if(!a)a="";if(!b)b="";return strcmp(a,b);}

static char g_concat_buf[4096];
char* pascak_concat(const char*a,const char*b){
  if(!a)a="";if(!b)b="";
  snprintf(g_concat_buf,sizeof(g_concat_buf),"%s%s",a,b);
  return g_concat_buf;
}

void pascak_bubble_sort_ints(int64_t*arr,int64_t n,cmp_t cmp){
  for(int64_t i=0;i<n-1;i++)
    for(int64_t j=0;j<n-1-i;j++)
      if(cmp((int)arr[j],(int)arr[j+1])>0){
        int64_t t=arr[j];arr[j]=arr[j+1];arr[j+1]=t;
      }
}

static void qsort_rec(int64_t*a,int64_t lo,int64_t hi,cmp_t cmp){
  if(lo>=hi)return;
  int64_t p=a[(lo+hi)/2],i=lo,j=hi;
  while(i<=j){
    while(cmp((int)a[i],(int)p)<0)i++;
    while(cmp((int)a[j],(int)p)>0)j--;
    if(i<=j){int64_t t=a[i];a[i]=a[j];a[j]=t;i++;j--;}
  }
  if(lo<j)qsort_rec(a,lo,j,cmp);
  if(i<hi)qsort_rec(a,i,hi,cmp);
}

void pascak_qsort_ints(int64_t*a,int64_t n,cmp_t cmp){
  if(n>1)qsort_rec(a,0,n-1,cmp);
}

int pascak_count_calls(int64_t*a,int64_t n,cb_i cb){
  for(int64_t i=0;i<n;i++)cb((int)a[i]);
  return(int)n;
}

typedef struct{int32_t x;int32_t y;}Point;
Point point_translate(Point p,int32_t dx,int32_t dy){
  Point r;r.x=p.x+dx;r.y=p.y+dy;return r;
}
int32_t point_dist_sq(Point a,Point b){
  int32_t dx=a.x-b.x,dy=a.y-b.y;return dx*dx+dy*dy;
}
void point_scale_inplace(Point*p,int32_t f,void*cb){
  if(p){p->x*=f;p->y*=f;}
}
