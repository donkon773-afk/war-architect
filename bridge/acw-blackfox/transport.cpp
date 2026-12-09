#include <windows.h>
#include <string>
#include <fstream>
#include <mutex>
#include <filesystem>
static std::mutex guard;
extern "C" __declspec(dllexport) void __stdcall RVExtensionVersion(char* out,int size){strncpy_s(out,size,"ACW BlackFox transport 2.1",_TRUNCATE);}
extern "C" __declspec(dllexport) void __stdcall RVExtension(char* out,int size,const char* input){
 std::lock_guard<std::mutex> lock(guard);std::string result="ERROR";
 try{
  std::string request(input);auto a=request.find('|'), b=request.find('|',a+1);
  std::string op=request.substr(0,a),channel=request.substr(a+1,b-a-1);
  if((channel!="live"&&channel!="qa")||a==std::string::npos)throw 1;
  // Fixed per-user folder outside AppData: packaged apps (MSIX) get AppData silently redirected,
  // which made the game and the relay look at two different folders.
  wchar_t home[32768];if(!GetEnvironmentVariableW(L"USERPROFILE",home,32768))throw 1;
  auto dir=std::filesystem::path(home)/L".blackfox"/L"arma-bridge"/channel;std::filesystem::create_directories(dir);
  if(op=="version")result="2";
  else if(op=="poll"){
   auto p=dir/L"commands.sqfdata";result="[]";
   if(std::filesystem::exists(p)&&std::filesystem::file_size(p)<static_cast<size_t>(size-1)){
    std::ifstream f(p,std::ios::binary);result=std::string(std::istreambuf_iterator<char>(f),{});
   }
  }else if(op=="state"&&b!=std::string::npos){
   auto payload=request.substr(b+1);if(payload.size()>262144)throw 1;
   auto tmp=dir/(L"state."+std::to_wstring(GetCurrentProcessId())+L".tmp");auto dest=dir/L"state.sqfdata";
   {std::ofstream f(tmp,std::ios::binary|std::ios::trunc);f.write(payload.data(),payload.size());if(!f)throw 1;}
   if(!MoveFileExW(tmp.c_str(),dest.c_str(),MOVEFILE_REPLACE_EXISTING|MOVEFILE_WRITE_THROUGH))throw 1;
   result="OK";
  }
 }catch(...){result="ERROR";}
 strncpy_s(out,size,result.c_str(),_TRUNCATE);
}
