#include <Rcpp.h>
#include <fstream>
#include <filesystem>
#include <cstring>
#include <cstdint>
#include <limits>
using namespace Rcpp;
template<class T>T at(const unsigned char* p){T v;std::memcpy(&v,p,sizeof(T));return v;}
struct Extra {std::string name;int type,components,offset;double scale,origin;};
struct Header {std::vector<Extra> extras;uint32_t offset;uint16_t size;uint8_t format;uint64_t count;double scale[3],origin[3];};
Header header(std::ifstream& in){unsigned char b[375]={};in.read((char*)b,375);if(in.gcount()<227||memcmp(b,"LASF",4))stop("Not a valid LAS file");if(b[104]&128)stop("Compressed LAZ must be streamed to LAS with rlas first");Header h;h.offset=at<uint32_t>(b+96);h.format=b[104]&63;h.size=at<uint16_t>(b+105);h.count=at<uint32_t>(b+107);if(b[25]>=4 && at<uint16_t>(b+94)>=375)h.count=at<uint64_t>(b+247);int sizes[]={20,28,26,34,57,63,30,36,38,59,67};if(h.format>10||h.size<sizes[h.format]||h.count>9007199254740991ULL)stop("Unsupported LAS point format, record length, or count");for(int c=0;c<3;c++){h.scale[c]=at<double>(b+131+c*8);h.origin[c]=at<double>(b+155+c*8);}in.clear();in.seekg(at<uint16_t>(b+94));uint32_t vlrs=at<uint32_t>(b+100);int extra_offset=sizes[h.format];
 for(uint32_t v=0;v<vlrs;v++){unsigned char vh[54];in.read((char*)vh,54);if(!in)stop("Truncated LAS VLR");int len=at<uint16_t>(vh+20);std::vector<unsigned char> payload(len);in.read((char*)payload.data(),len);if(!in)stop("Truncated VLR payload");if(std::string((char*)vh+2,9)=="LASF_Spec" && at<uint16_t>(vh+18)==4){int widths[]={0,1,1,2,2,4,4,8,8,4,8};for(int off=0;off+192<=len;off+=192){auto e=payload.data()+off;int rawtype=e[2],type=rawtype?((rawtype-1)%10)+1:0,components=rawtype?((rawtype-1)/10)+1:1;int width=rawtype?widths[type]*components:e[3];std::string name((char*)e+4,strnlen((char*)e+4,32));double scale=(e[3]&8)?at<double>(e+112):1,origin=(e[3]&16)?at<double>(e+136):0;if(type>0&&components==1&&!name.empty())h.extras.push_back({name,type,components,extra_offset,scale,origin});extra_offset+=width;}}}
 if(extra_offset>h.size)stop("Extra byte descriptors exceed LAS record length");in.clear();return h;}
extern "C" SEXP pn_las_info(SEXP file){BEGIN_RCPP
 std::ifstream in(std::filesystem::u8path(as<std::string>(file)),std::ios::binary);if(!in)stop("Cannot open LAS");auto h=header(in);return List::create(_["count"]=(double)h.count,_["format"]=h.format,_["record_size"]=h.size);
END_RCPP}
// Narrow writer for this package's DALES LAS 1.2 format-0 files. Preserve every
// original point byte; extend the existing Extra Bytes VLR and each record.
extern "C" SEXP pn_las_append_label(SEXP source,SEXP destination,SEXP labels){BEGIN_RCPP
 auto src=std::filesystem::u8path(as<std::string>(source));auto dst=std::filesystem::u8path(as<std::string>(destination));auto lab=std::filesystem::u8path(as<std::string>(labels));
 if(src==dst||lab==dst||std::filesystem::exists(dst))stop("Segmented temporary output must be a new file");
 std::ifstream in(src,std::ios::binary),label(lab,std::ios::binary);if(!in||!label)stop("Cannot open source LAS or label bytes");auto h=header(in);
 if(h.format!=0||h.offset<227||h.offset>16*1024*1024||h.size==65535)stop("Label writer supports DALES LAS 1.2 format 0 with a bounded header");
 if(std::filesystem::file_size(lab)!=h.count||std::filesystem::file_size(src)!=(uint64_t)h.offset+h.count*h.size)stop("LAS/label byte counts differ or source has unsupported trailing data");
 std::vector<unsigned char> prefix(h.offset);in.seekg(0);in.read((char*)prefix.data(),prefix.size());
 if(!in||prefix[24]!=1||prefix[25]!=2||at<uint16_t>(prefix.data()+94)!=227)stop("Label writer requires a LAS 1.2 header");
 int widths[]={0,1,1,2,2,4,4,8,8,4,8};int described=20;for(auto e:h.extras){if(e.name=="pred_label")stop("Source already has pred_label");if(e.offset!=described)stop("Unsupported extra byte layout");described+=widths[e.type];}
 if(described!=h.size)stop("Undescribed or nonscalar extra bytes are unsupported");
 size_t cursor=227,extra_header=0,insert_at=0;uint32_t vlrs=at<uint32_t>(prefix.data()+100);
 for(uint32_t i=0;i<vlrs;i++){if(cursor+54>prefix.size())stop("Malformed source VLR");int len=at<uint16_t>(prefix.data()+cursor+20);if(cursor+54+len>prefix.size())stop("Malformed VLR payload");if(std::string((char*)prefix.data()+cursor+2,9)=="LASF_Spec"&&at<uint16_t>(prefix.data()+cursor+18)==4){if(extra_header||len>65535-192)stop("Unsupported Extra Bytes VLR");extra_header=cursor;insert_at=cursor+54+len;}cursor+=54+len;}
 std::vector<unsigned char> descriptor(192,0);descriptor[2]=1;std::memcpy(descriptor.data()+4,"pred_label",10);std::memcpy(descriptor.data()+160,"PointNeXt semantic class code",28);
 uint32_t added=192;
 if(extra_header){uint16_t len=at<uint16_t>(prefix.data()+extra_header+20)+192;std::memcpy(prefix.data()+extra_header+20,&len,2);prefix.insert(prefix.begin()+insert_at,descriptor.begin(),descriptor.end());}
 else {std::vector<unsigned char> vlr(54,0);std::memcpy(vlr.data()+2,"LASF_Spec",9);uint16_t id=4,len=192;std::memcpy(vlr.data()+18,&id,2);std::memcpy(vlr.data()+20,&len,2);vlr.insert(vlr.end(),descriptor.begin(),descriptor.end());prefix.insert(prefix.end(),vlr.begin(),vlr.end());added=246;vlrs++;std::memcpy(prefix.data()+100,&vlrs,4);}
 uint32_t offset=h.offset+added;uint16_t record=h.size+1;std::memcpy(prefix.data()+96,&offset,4);std::memcpy(prefix.data()+105,&record,2);
 std::ofstream out(dst,std::ios::binary);if(!out)stop("Cannot create segmented LAS");out.write((char*)prefix.data(),prefix.size());in.seekg(h.offset);
 const size_t capacity=8192;std::vector<unsigned char> records(capacity*h.size),values(capacity),extended(capacity*record);
 for(uint64_t start=0;start<h.count;start+=capacity){size_t n=std::min<uint64_t>(capacity,h.count-start);in.read((char*)records.data(),n*h.size);label.read((char*)values.data(),n);if(!in||!label)stop("Truncated source or labels");for(size_t i=0;i<n;i++){std::memcpy(extended.data()+i*record,records.data()+i*h.size,h.size);extended[i*record+h.size]=values[i];}out.write((char*)extended.data(),n*record);if(!out)stop("Segmented LAS write failed (disk space?)");Rcpp::checkUserInterrupt();}
 out.close();if(!out)stop("Segmented LAS close failed");return wrap((double)h.count);
END_RCPP}
extern "C" SEXP pn_las_read(SEXP file,SEXP offset,SEXP count){BEGIN_RCPP
 std::ifstream in(std::filesystem::u8path(as<std::string>(file)),std::ios::binary);if(!in)stop("Cannot open LAS");auto h=header(in);double start=as<double>(offset);int n=as<int>(count);if(start<0||start!=std::floor(start)||n<1||n>1000000)stop("Invalid LAS chunk range");uint64_t begin=(uint64_t)start;if(begin>h.count)stop("LAS chunk exceeds count");n=(int)std::min<uint64_t>(n,h.count-begin);
 NumericMatrix xyz(n,3);NumericVector id(n),intensity(n),red(n,NA_REAL),green(n,NA_REAL),blue(n,NA_REAL),classification(n);std::vector<NumericVector> extras;for(auto e:h.extras)extras.emplace_back(n);std::vector<unsigned char> rec(h.size);in.seekg(h.offset+begin*h.size);
 for(int i=0;i<n;i++){in.read((char*)rec.data(),h.size);if(!in)stop("Truncated LAS point records");auto p=rec.data();for(int c=0;c<3;c++)xyz(i,c)=at<int32_t>(p+c*4)*h.scale[c]+h.origin[c];id[i]=(double)(begin+i+1);intensity[i]=at<uint16_t>(p+12);classification[i]=h.format<=5?(p[15]&31):p[16];int rgb=h.format==2?20:(h.format==3||h.format==5?28:(h.format==7||h.format==8||h.format==10?30:-1));if(rgb>=0){red[i]=at<uint16_t>(p+rgb);green[i]=at<uint16_t>(p+rgb+2);blue[i]=at<uint16_t>(p+rgb+4);}
 for(size_t j=0;j<h.extras.size();j++){auto e=h.extras[j];auto r=p+e.offset;double value=NA_REAL;switch(e.type){case 1:value=at<uint8_t>(r);break;case 2:value=at<int8_t>(r);break;case 3:value=at<uint16_t>(r);break;case 4:value=at<int16_t>(r);break;case 5:value=at<uint32_t>(r);break;case 6:value=at<int32_t>(r);break;case 7:value=at<uint64_t>(r);break;case 8:value=at<int64_t>(r);break;case 9:value=at<float>(r);break;case 10:value=at<double>(r);break;}extras[j][i]=value*e.scale+e.origin;}}
 List attributes=List::create(_["Intensity"]=intensity,_["Red"]=red,_["Green"]=green,_["Blue"]=blue,_["Classification"]=classification);for(size_t j=0;j<h.extras.size();j++)attributes[h.extras[j].name]=extras[j];attributes.attr("class")="data.frame";attributes.attr("row.names")=IntegerVector::create(NA_INTEGER,-n);
 return List::create(_["id"]=id,_["xyz"]=xyz,_["attributes"]=attributes);
END_RCPP}
extern "C" SEXP pn_acc_init(SEXP file,SEXP count,SEXP classes){BEGIN_RCPP
 double n=as<double>(count);int k=as<int>(classes);if(n<1||n!=std::floor(n)||k<2||n>9e15/(8*(k+2)))stop("invalid accumulator dimensions");std::ofstream out(std::filesystem::u8path(as<std::string>(file)),std::ios::binary|std::ios::trunc);if(!out)stop("Cannot create accumulator");out.seekp((uint64_t)n*(k+2)*8-1);out.put(0);if(!out)stop("Accumulator allocation failed (disk space?)");return wrap(true);
END_RCPP}
extern "C" SEXP pn_acc_add(SEXP file,SEXP ids,SEXP probs,SEXP weights,SEXP count){BEGIN_RCPP
 NumericVector id(ids),w(weights);NumericMatrix p(probs);int k=p.ncol(),n=p.nrow();double total=as<double>(count);if(id.size()!=n||w.size()!=n)stop("accumulator shape mismatch");std::fstream io(std::filesystem::u8path(as<std::string>(file)),std::ios::binary|std::ios::in|std::ios::out);if(!io)stop("Cannot open accumulator");// A bounded 256-record page avoids a read/write seek for every point.
 const uint64_t page_records=256;uint64_t active=UINT64_MAX;size_t used=0;bool dirty=false;std::vector<double> page(page_records*(k+2));
 auto flush=[&](){if(dirty){io.seekp(active*page_records*(k+2)*8);io.write((char*)page.data(),used*(k+2)*8);if(!io)stop("Accumulator page write failed");dirty=false;}};
 for(int i=0;i<n;i++){
  if(id[i]<1||id[i]>total||id[i]!=std::floor(id[i])||!std::isfinite(w[i])||w[i]<=0)stop("Invalid point ID/weight");
  uint64_t record=(uint64_t)(id[i]-1),which=record/page_records;
  if(which!=active){flush();active=which;used=(size_t)std::min<uint64_t>(page_records,(uint64_t)total-active*page_records);io.seekg(active*page_records*(k+2)*8);io.read((char*)page.data(),used*(k+2)*8);if(!io)stop("Accumulator page read failed");}
  double* row=page.data()+(record%page_records)*(k+2);
  for(int c=0;c<k;c++){if(!std::isfinite(p(i,c))||p(i,c)<0||p(i,c)>1.00001)stop("Invalid class probability");row[c]+=w[i]*p(i,c);}row[k]+=w[i];row[k+1]+=1;dirty=true;
 }
 flush();
 return wrap(true);
END_RCPP}
extern "C" SEXP pn_acc_read(SEXP file,SEXP offset,SEXP count,SEXP classes){BEGIN_RCPP
 int k=as<int>(classes),n=as<int>(count);double start=as<double>(offset);if(k<2||n<0||n>1000000||start<0)stop("invalid accumulator read");std::ifstream in(std::filesystem::u8path(as<std::string>(file)),std::ios::binary);if(!in)stop("Cannot open accumulator");in.seekg((uint64_t)start*(k+2)*8);NumericMatrix out(n,k+2);std::vector<double> row(k+2);for(int i=0;i<n;i++){in.read((char*)row.data(),row.size()*8);if(!in)stop("Accumulator read failed");for(int c=0;c<k+2;c++)out(i,c)=row[c];}return out;
END_RCPP}

#ifdef _WIN32
#include <windows.h>
#include <psapi.h>
#endif
extern "C" SEXP pn_memory(){BEGIN_RCPP
#ifdef _WIN32
 PROCESS_MEMORY_COUNTERS_EX p={};p.cb=sizeof(p);if(!K32GetProcessMemoryInfo(GetCurrentProcess(),(PROCESS_MEMORY_COUNTERS*)&p,sizeof(p)))stop("Memory query failed");return NumericVector::create(_["working_set"]=(double)p.WorkingSetSize,_["peak_working_set"]=(double)p.PeakWorkingSetSize,_["private_bytes"]=(double)p.PrivateUsage);
#else
 return NumericVector::create(_["working_set"]=NA_REAL,_["peak_working_set"]=NA_REAL,_["private_bytes"]=NA_REAL);
#endif
END_RCPP}

#include <chrono>
extern "C" SEXP pn_clock(){return Rcpp::wrap(std::chrono::duration<double>(std::chrono::steady_clock::now().time_since_epoch()).count());}
