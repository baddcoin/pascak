{$MODE OBJFPC}{$H+}
{$INTERFACES CORBA}
program pascak;

uses
  pascak_engine,
  pascak_gui,
  pascak_crypto_trading,
  pascak_time,
  pascak_math,
  pascak_crypto,
  pascak_string,
  pascak_bit_ops,
  pascak_fs_natives,
  pascak_net_natives,
  pascak_sqlite_natives,
  pascak_json,
  pascak_exec,
  pascak_logging,
  pascak_config,
  pascak_metrics,
  pascak_health,
  pascak_test_framework,
  pascak_signal,
  pascak_http_client,
  pascak_http_server,
  pascak_http_h2,
  pascak_ws_server,
  pascak_ws_client,
  pascak_ws_dispatch,
  pascak_cotask,
  pascak_async_tasks,
  pascak_gui_pathc,
  pascak_dev_tools,
  pascak_ffi_callback,
  pascak_ffi_stubs,
  pascak_ffi_struct,
  pascak_ffi_dll;

begin

  RunCLI;
end.
