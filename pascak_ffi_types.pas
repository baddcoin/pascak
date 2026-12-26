unit pascak_ffi_types;

{$MODE OBJFPC}{$H+}

interface

type
  Pffi_type = Pointer;
  Pffi_cif = Pointer;
  Pffi_closure = Pointer;

  Tffi_prep_cif = function(cif: Pffi_cif; abi: Integer; nargs: Cardinal;
                            rtype: Pffi_type; atypes: Pointer): Integer; cdecl;
  Tffi_prep_closure_loc = function(closure: Pffi_closure; cif: Pffi_cif;
                            fun: Pointer; user_data: Pointer;
                            codeloc: Pointer): Integer; cdecl;
  Tffi_call = procedure(cif: Pointer; fn: Pointer; rvalue: Pointer; avalue: Pointer); cdecl;
  Tffi_closure_alloc = function(size: NativeUInt; code: PPointer): Pointer; cdecl;
  Tffi_closure_free = procedure(writable: Pointer); cdecl;

implementation

end.
