unit pascak_gui;

{$MODE OBJFPC}{$H+}
{$INTERFACES CORBA}

interface

uses
  Classes, SysUtils, fgl, contnrs, dynlibs,
  pascak_engine,
  pascak_error_handler,        
  pascak_runtime_types,
  pascak_sandbox,
  pascak_vm_instruction_types;

type
  TGuiTextureEntry = class;
  TGuiSDLWindow = class;
  
  PSDL_Rect = ^TSDL_Rect;
  TSDL_Rect = record
    x, y, w, h: Int32;
  end;

  PSDL_Color = ^TSDL_Color;
  TSDL_Color = record
    r, g, b, a: UInt8;
  end;
  
  TGuiTextureMap = specialize TFPGMap<Integer, TGuiTextureEntry>;
  TGuiSoundMap = specialize TFPGMap<Integer, Pointer>;
  TGuiWindowMap = specialize TFPGMap<Integer, TGuiSDLWindow>;
  
  { v1.11.15: widget base class (Phase 2a) }
  TGuiWidget = class
  public
    ID: Integer;
    OwnerWindow: Pointer;
    X, Y, W, H: Integer;
    Visible: Boolean;
    Enabled: Boolean;
    { v1.11.16: click tracking for testing event dispatch }
    ClickCount: Integer;
    { v1.11.17: focus chain + key tracking }
    Focusable: Boolean;
    KeyCount: Integer;
    { v1.11.19: hover state (base -- any widget can react) }
    Hovered: Boolean;
    { v1.11.24: focus state (synced from W.FocusedWidgetID) }
    Focused: Boolean;
    { v1.12.6: scroll container management flag (skip direct render + hit-test) }
    ScrollManaged: Boolean;
    { v1.11.43: theming colors (base class -- all widgets inherit) }
    BgR, BgG, BgB: UInt8;
    FgR, FgG, FgB: UInt8;
    HoverR, HoverG, HoverB: UInt8;
    BdR, BdG, BdB: UInt8;
    constructor Create(AID: Integer; AOwner: Pointer);
    procedure Draw(GuiState: Pointer); virtual; abstract;
    { v1.11.33: popup layer (rendered after all widgets' Draw) -- empty default }
    procedure DrawPopup(GuiState: Pointer); virtual;
    { v1.11.16: event handlers -- return True if event consumed }
    function HandleMouse(MX, MY, Btn: Integer; Down: Boolean): Boolean; virtual;
    function HandleKey(const Key: string; Down: Boolean): Boolean; virtual;
    function HandleText(const UTF8: string): Boolean; virtual;
  end;
  
  TGuiTextureEntry = class
  public
    Tex: Pointer;
    Width: Integer;
    Height: Integer;
    constructor Create(ATex: Pointer; AW, AH: Integer);
  end;

  { v1.11.15: minimal concrete widget for testing infrastructure }
  TGuiPlaceholderWidget = class(TGuiWidget)
  public
    A: UInt8;
    constructor Create(AID: Integer; AOwner: Pointer;
      AX, AY, AW, AH: Integer; AR, AG, AB, AA: UInt8);
    procedure Draw(GuiState: Pointer); override;
    { v1.11.16: mouse event dispatch }
    function HandleMouse(MX, MY, Btn: Integer; Down: Boolean): Boolean; override;
    { v1.11.17: keyboard event dispatch }
    function HandleKey(const Key: string; Down: Boolean): Boolean; override;
    function HandleText(const UTF8: string): Boolean; override;
  end;

  { v1.11.18: Button widget (Phase 3 MVP) -- visual + click tracking.
    onClick callback deferred to Phase 3b (needs VM context design).
    Note: Caption (not Label) -- Label is Pascal reserved word. }
  TGuiButton = class(TGuiWidget)
  public
    Caption: string;
    Pressed: Boolean;
    { v1.11.20: optional onClick callback (invoked via mini-VM) }
    OnClick: TValue;
    constructor Create(AID: Integer; AOwner: Pointer;
      AX, AY, AW, AH: Integer; const ACaption: string;
      AR, AG, AB: UInt8);
    destructor Destroy; override;
    procedure Draw(GuiState: Pointer); override;
    function HandleMouse(MX, MY, Btn: Integer; Down: Boolean): Boolean; override;
    function HandleKey(const Key: string; Down: Boolean): Boolean; override;
  end;

  { v1.11.21: Edit widget (Phase 4a) -- single-line text input.
    Phase 4a: basic typing + backspace + cursor movement.
    Phase 4b+: selection, clipboard, HOME/END, scroll. }
  { v1.12.6: Scroll container widget (Phase 7f) -- clips + offsets children. }
  TGuiScrollContainer = class(TGuiWidget)
  public
    Children: TList;
    ScrollX, ScrollY: Integer;
    MaxScrollX, MaxScrollY: Integer;  { v1.13.2: computed from children }
    constructor Create(AID: Integer; AOwner: Pointer;
      AX, AY, AW, AH: Integer);
    destructor Destroy; override;
    procedure AddChild(C: TGuiWidget);
    procedure RecomputeBounds;
    procedure ClampScroll;
    procedure Draw(GuiState: Pointer); override;
    function HandleMouse(MX, MY, Btn: Integer; Down: Boolean): Boolean; override;
  end;

  { v1.12.5: Standalone scrollbar widget (Phase 7e) -- draggable. }
  TGuiScrollBar = class(TGuiWidget)
  public
    Vertical: Boolean;
    ContentSize: Integer;
    ViewportSize: Integer;
    Value: Integer;
    Dragging: Boolean;
    DragStartPos: Integer;
    DragStartValue: Integer;
    OnChange: TValue;
    constructor Create(AID: Integer; AOwner: Pointer;
      AX, AY, AW, AH: Integer; AVertical: Boolean;
      AContentSize, AViewportSize: Integer);
    destructor Destroy; override;
    function MaxScroll: Integer;
    function ThumbLen: Integer;
    function ThumbPos: Integer;
    procedure ClampValue;
    procedure Draw(GuiState: Pointer); override;
    function HandleMouse(MX, MY, Btn: Integer; Down: Boolean): Boolean; override;
  end;

  { v1.12.2: Progress bar widget (Phase 7b) -- value 0..100. }
  TGuiProgressBar = class(TGuiWidget)
  public
    Value: Integer;  { 0..100 }
    Vertical: Boolean;  { v1.13.1: orientation, default False (horizontal) }
    constructor Create(AID: Integer; AOwner: Pointer;
      AX, AY, AW, AH: Integer; AInitialValue: Integer);
    procedure Draw(GuiState: Pointer); override;
  end;

  { v1.12.1: Label widget (Phase 7) -- static text display. }
  TGuiLabel = class(TGuiWidget)
  public
    Caption: string;
    Align: Integer;  { 0=left, 1=center, 2=right }
    constructor Create(AID: Integer; AOwner: Pointer;
      AX, AY, AW, AH: Integer; const ACaption: string; AAlign: Integer);
    procedure Draw(GuiState: Pointer); override;
  end;

  TGuiEdit = class(TGuiWidget)
  public
    EditText: string;        // UTF-8 buffer
    CursorPos: Integer;      // byte index (0..Length)
    SelAnchor: Integer;      // v1.11.25: selection anchor (-1 = none)
    DragActive: Boolean;     // v1.11.41: mouse drag selection state
    FontHeight: Integer;     // v1.11.30: measured glyph height
    constructor Create(AID: Integer; AOwner: Pointer;
      AX, AY, AW: Integer; const AInitial: string;
      ABgR, ABgG, ABgB: UInt8);
    procedure Draw(GuiState: Pointer); override;
    function HandleKey(const Key: string; Down: Boolean): Boolean; override;
    function HandleText(const UTF8: string): Boolean; override;
    { v1.11.24: click-to-focus + cursor position }
    function HandleMouse(MX, MY, Btn: Integer; Down: Boolean): Boolean; override;
  end;

  { v1.11.27: Memo widget (Phase 5a) -- multi-line text editor.
    Selection + clipboard across lines deferred to Phase 5b.
    Line numbers + wrap + scrollbar deferred to Phase 5c. }
  TGuiMemo = class(TGuiWidget)
  public
    Lines: TStringList;
    CursorLine: Integer;    // 0..Lines.Count-1
    CursorCol: Integer;     // byte offset within Lines[CursorLine]
    ScrollTop: Integer;     // first visible line index
    LineHeight: Integer;    // pixels per line (FontHeight + LineSpacing)
    FontHeight: Integer;    // v1.11.30: measured glyph height
    { v1.11.30: spacing configurable }
    LineSpacing: Integer;   // extra space between lines (default 4)
    PadTop: Integer;        // space above first line (default 4)
    PadBottom: Integer;     // space below last line (default 4)
    PadLeft: Integer;       // space at left edge (default 4)
    { v1.11.28: selection anchor (line, col) -- -1 = no selection }
    SelAnchorLine: Integer;
    SelAnchorCol: Integer;
    { v1.11.29: scrollbar }
    ScrollBarWidth: Integer;
    DraggingScroll: Boolean;
    DragStartY: Integer;
    DragStartTop: Integer;
    { v1.11.31: word wrap (Phase 5c-3a -- rendering only, cursor remap in 5c-3b) }
    WrapEnabled: Boolean;
    VisualLines: TStringList;
    VisualToLogical: TList;      // visual index -> logical line index
    VisualStartCol: TList;       // visual index -> start byte col in logical
    { v1.11.32: line numbers gutter }
    LineNumbersEnabled: Boolean;
    GutterWidth: Integer;
    constructor Create(AID: Integer; AOwner: Pointer;
      AX, AY, AW, AH: Integer; const AInitial: string;
      ABgR, ABgG, ABgB: UInt8);
    destructor Destroy; override;
    procedure Draw(GuiState: Pointer); override;
    function HandleKey(const Key: string; Down: Boolean): Boolean; override;
    function HandleText(const UTF8: string): Boolean; override;
    function HandleMouse(MX, MY, Btn: Integer; Down: Boolean): Boolean; override;
    procedure SplitFromText(const S: string);
    function JoinToText: string;
    procedure RebuildVisualLines;
    procedure EnsureCursorVisible;
    function VisibleLineCount: Integer;
    function VisualLineCount: Integer;
  end;

  { v1.11.33: ComboBox widget -- dropdown selection with popup layer }
  TGuiComboBox = class(TGuiWidget)
  public
    Items: TStringList;
    SelectedIdx: Integer;      // -1 = no selection
    DropdownOpen: Boolean;
    HoveredItemIdx: Integer;
    ItemHeight: Integer;
    constructor Create(AID: Integer; AOwner: Pointer;
      AX, AY, AW: Integer; const AInitial: string;
      ABgR, ABgG, ABgB: UInt8);
    destructor Destroy; override;
    procedure Draw(GuiState: Pointer); override;
    procedure DrawPopup(GuiState: Pointer); override;
    function HandleMouse(MX, MY, Btn: Integer; Down: Boolean): Boolean; override;
    function HandleKey(const Key: string; Down: Boolean): Boolean; override;
    function PopupContains(MX, MY: Integer): Boolean;
    procedure ClosePopup;
    function SelectedText: string;
  end;

  { v1.11.34: ListBox widget -- scrollable list with selection.
    No popup layer (always visible). Uses scrollbar pattern from Memo. }
  TGuiListBox = class(TGuiWidget)
  public
    Items: TStringList;
    SelectedIdx: Integer;      // -1 = no selection
    ScrollTop: Integer;        // first visible item index
    HoveredItemIdx: Integer;
    ItemHeight: Integer;
    ScrollBarWidth: Integer;
    DraggingScroll: Boolean;
    DragStartY: Integer;
    DragStartTop: Integer;
    constructor Create(AID: Integer; AOwner: Pointer;
      AX, AY, AW, AH: Integer; const AInitial: string;
      ABgR, ABgG, ABgB: UInt8);
    destructor Destroy; override;
    procedure Draw(GuiState: Pointer); override;
    function HandleMouse(MX, MY, Btn: Integer; Down: Boolean): Boolean; override;
    function HandleKey(const Key: string; Down: Boolean): Boolean; override;
    function VisibleItemCount: Integer;
    procedure EnsureSelectedVisible;
    function SelectedText: string;
  end;

  { v1.11.35: Checkbox widget -- toggle with caption }
  TGuiCheckbox = class(TGuiWidget)
  public
    Caption: string;
    Checked: Boolean;
    BoxSize: Integer;
    constructor Create(AID: Integer; AOwner: Pointer;
      AX, AY: Integer; const ACaption: string; AChecked: Boolean;
      ABgR, ABgG, ABgB: UInt8);
    procedure Draw(GuiState: Pointer); override;
    function HandleMouse(MX, MY, Btn: Integer; Down: Boolean): Boolean; override;
    function HandleKey(const Key: string; Down: Boolean): Boolean; override;
  end;

  { v1.11.35: Radio widget -- mutually exclusive within same GroupId }
  TGuiRadio = class(TGuiWidget)
  public
    Caption: string;
    Checked: Boolean;
    GroupId: Integer;
    BoxSize: Integer;
    constructor Create(AID: Integer; AOwner: Pointer;
      AX, AY: Integer; const ACaption: string; AGroupId: Integer;
      AChecked: Boolean; ABgR, ABgG, ABgB: UInt8);
    procedure Draw(GuiState: Pointer); override;
    function HandleMouse(MX, MY, Btn: Integer; Down: Boolean): Boolean; override;
    function HandleKey(const Key: string; Down: Boolean): Boolean; override;
    procedure SelectSelf;
  end;

  TGuiSDLWindow = class
  public
    Window: Pointer;
    Renderer: Pointer;
    EventBuf: Pointer;
    Width, Height: Integer;
    Title: string;
    IsClosed: Boolean;
    { v1.11.15: widget toolkit }
    Widgets: TObjectList;
    { v1.11.16: event dispatch state }
    FocusedWidgetID: Integer;
    MouseCaptureID: Integer;
    constructor Create(AWin, ARen: Pointer; AW, AH: Integer; const AT: string);
    destructor Destroy; override;
  end;

  { v1.12.3: Alert modal dialog (Phase 7c) -- standalone, not widget }
  TGuiAlert = class
  public
    Title: string;
    Message: string;
    OnOK: TValue;
    OnNo: TValue;
    IsConfirm: Boolean;
    OKX, OKY, OKW, OKH: Integer;
    NoX, NoY, NoW, NoH: Integer;
    BoxX, BoxY, BoxW, BoxH: Integer;
    constructor Create(const ATitle, AMessage: string; AOnOK: TValue);
    destructor Destroy; override;
    procedure Draw(GuiState: Pointer);
    function HandleMouse(MX, MY, Btn: Integer; Down: Boolean): Boolean;
    function HandleKey(const Key: string; Down: Boolean): Boolean;
  end;

  TGuiSDLState = class
  public
    LibHandle: TLibHandle;
    TTFHandle: TLibHandle;
    Window: Pointer;
    Renderer: Pointer;
    EventBuf: Pointer;
    Font: Pointer;
    FontSize: Integer;
    FontPath: string;
    IsTTFInit: Boolean;
    ImageHandle: TLibHandle;
    Textures: TGuiTextureMap;
    NextTexID: Integer;
    Windows: TGuiWindowMap;
    NextWindowID: Integer;
    FocusedWindowID: Integer;
    MixerHandle: TLibHandle;
    IsMixerInit: Boolean;
    CurrentMusic: Pointer;
    SoundMap: TGuiSoundMap;
    NextSoundID: Integer;
    { v1.11.14: keyboard state + text input }
    PressedKeys: TStringList;
    TextInputActive: Boolean;
    { v1.11.15: widget toolkit }
    NextWidgetID: Integer;
    { v1.12.3: active alert modal -- nil if no modal open }
    ActiveAlert: TGuiAlert;
    { v1.10.0: Hi-DPI support }
    FDPIScale: Double;
    FAutoScale: Boolean;
    pGetDisplayDPI: function(displayIndex: Int32; ddpi, hdpi, vdpi: PSingle): Int32; cdecl;
    IsInit: Boolean;
    IsClosed: Boolean;
    LastError: string;
    pInit: function(flags: UInt32): Int32; cdecl;
    pQuit: procedure(); cdecl;
    pCreateWindow: function(title: PAnsiChar; x, y, w, h: Int32; flags: UInt32): Pointer; cdecl;
    pDestroyWindow: procedure(win: Pointer); cdecl;
    pGetError: function(): PAnsiChar; cdecl;
    pPollEvent: function(event: Pointer): Int32; cdecl;
    { v1.11.14: text input }
    pStartTextInput: procedure(); cdecl;
    pStopTextInput: procedure(); cdecl;
    { v1.11.26: clipboard }
    pGetClipboardText: function(): PAnsiChar; cdecl;
    pSetClipboardText: function(text: PAnsiChar): Int32; cdecl;
    pSDLFree: procedure(mem: Pointer); cdecl;
    pSetWindowTitle: procedure(win: Pointer; title: PAnsiChar); cdecl;
    pGetTicks: function(): UInt32; cdecl;
    pDelay: procedure(ms: UInt32); cdecl;
    pCreateRenderer: function(win: Pointer; index: Int32; flags: UInt32): Pointer; cdecl;
    pDestroyRenderer: procedure(ren: Pointer); cdecl;
    pSetRenderDrawColor: function(ren: Pointer; r, g, b, a: UInt8): Int32; cdecl;
    pRenderClear: function(ren: Pointer): Int32; cdecl;
    pRenderPresent: procedure(ren: Pointer); cdecl;
    pRenderDrawPoint: function(ren: Pointer; x, y: Int32): Int32; cdecl;
    pRenderDrawLine: function(ren: Pointer; x1, y1, x2, y2: Int32): Int32; cdecl;
    pRenderDrawRect: function(ren: Pointer; rect: Pointer): Int32; cdecl;
    pRenderFillRect: function(ren: Pointer; rect: Pointer): Int32; cdecl;
    { v1.12.6: clip rect for scroll container }
    pRenderSetClipRect: function(ren: Pointer; rect: Pointer): Int32; cdecl;
    pGetMouseState: function(x, y: PInt32): UInt32; cdecl;
    pIMG_Load: function(fpath: PAnsiChar): Pointer; cdecl;
    pQueryTexture: function(tex: Pointer; fmt, access, w, h: Pointer): Int32; cdecl;
    pSDL_RWFromFile: function(fpath, mode: PAnsiChar): Pointer; cdecl;
    pMix_OpenAudio: function(freq: Int32; fmt: UInt16; channels, chunksize: Int32): Int32; cdecl;
    pMix_CloseAudio: procedure(); cdecl;
    pMix_LoadMUS: function(fpath: PAnsiChar): Pointer; cdecl;
    pMix_PlayMusic: function(music: Pointer; loops: Int32): Int32; cdecl;
    pMix_PauseMusic: procedure(); cdecl;
    pMix_ResumeMusic: procedure(); cdecl;
    pMix_HaltMusic: function(): Int32; cdecl;
    pMix_FreeMusic: procedure(music: Pointer); cdecl;
    pMix_LoadWAV_RW: function(src: Pointer; freesrc: Int32): Pointer; cdecl;
    pMix_PlayChannel: function(channel: Int32; chunk: Pointer; loops: Int32): Int32; cdecl;
    pMix_FreeChunk: procedure(chunk: Pointer); cdecl;
    pMix_GetMusicPosition: function(music: Pointer): Double; cdecl;
    pMix_MusicDuration: function(music: Pointer): Double; cdecl;
    pMix_SetMusicPosition: function(position: Double): Int32; cdecl;
    pMix_VolumeMusic: function(volume: Int32): Int32; cdecl;
    pMix_PlayingMusic: function(): Int32; cdecl;
    pMix_PausedMusic: function(): Int32; cdecl;
    pCreateTextureFromSurface: function(ren, surface: Pointer): Pointer; cdecl;
    pRenderCopy: function(ren, tex, srcrect, dstrect: Pointer): Int32; cdecl;
    pDestroyTexture: procedure(tex: Pointer); cdecl;
    pFreeSurface: procedure(surface: Pointer); cdecl;
    pTTF_Init: function(): Int32; cdecl;
    pTTF_Quit: procedure(); cdecl;
    pTTF_OpenFont: function(fpath: PAnsiChar; ptsize: Int32): Pointer; cdecl;
    pTTF_CloseFont: procedure(font: Pointer); cdecl;
    pTTF_RenderText_Blended: function(font: Pointer; text: PAnsiChar; color: TSDL_Color): Pointer; cdecl;
    pTTF_SizeText: function(font: Pointer; text: PAnsiChar; w, h: PInt32): Int32; cdecl;
    LastMouseX: Integer;
    LastMouseY: Integer;
    MouseButtonState: UInt32;
    ModState: UInt16;
    constructor Create;
    destructor Destroy; override;
    procedure EnsureCleanup;
  end;

{ Registrasi native GUI SDL (Path D — gui2.*) ke environment engine.
  Di-wire otomatis via initialization di bawah. }
procedure InitGui2Natives(Env: TSymbolTable);


implementation
var
  GGuiSDL: TGuiSDLState = nil;
  { v1.11.20: call env set by poll() for widget onClick callback invocation }
  GGuiPollCallEnv: TSymbolTable = nil;
  
const
  SDL_INIT_VIDEO            = $20;
  SDL_WINDOWPOS_UNDEFINED   = $1FFF0000;
  SDL_WINDOW_SHOWN          = $4;
  SDL_RENDERER_ACCELERATED  = $2;
  SDL_RENDERER_PRESENTVSYNC = $4;
  SDL_QUIT_EVENT            = $100;
  SDL_KEYDOWN               = $300;
  SDL_KEYUP                 = $301;
  SDL_TEXTINPUT             = $303;
  SDL_MOUSEMOTION           = $400;
  SDL_MOUSEBUTTONDOWN       = $401;
  SDL_MOUSEBUTTONUP         = $402;
  SDL_MOUSEWHEEL            = $403;
  SDLK_ESCAPE               = 27;
  KMOD_SHIFT                = $0003;
  KMOD_CTRL                 = $00C0;
  KMOD_ALT                  = $0300;
  
{ v1.11.15: widget base class implementation }
constructor TGuiWidget.Create(AID: Integer; AOwner: Pointer);
begin
  inherited Create;
  ID := AID;
  OwnerWindow := AOwner;
  X := 0; Y := 0; W := 100; H := 30;
  Visible := True;
  Enabled := True;
  ClickCount := 0;
  Focusable := True;
  KeyCount := 0;
  Hovered := False;
  Focused := False;
  ScrollManaged := False;
  { v1.11.43: theming defaults }
  BgR := 60; BgG := 60; BgB := 60;
  FgR := 255; FgG := 255; FgB := 255;
  HoverR := 90; HoverG := 90; HoverB := 90;
  BdR := 100; BdG := 100; BdB := 100;
end;

{ v1.11.33: default DrawPopup -- no-op }
procedure TGuiWidget.DrawPopup(GuiState: Pointer);
begin
  { default: no popup layer }
end;

{ v1.11.16: default event handlers -- not consumed }
function TGuiWidget.HandleMouse(MX, MY, Btn: Integer; Down: Boolean): Boolean;
begin
  Result := False;
end;

function TGuiWidget.HandleKey(const Key: string; Down: Boolean): Boolean;
begin
  Result := False;
end;

function TGuiWidget.HandleText(const UTF8: string): Boolean;
begin
  Result := False;
end;

constructor TGuiSDLWindow.Create(AWin, ARen: Pointer; AW, AH: Integer; const AT: string);
begin
  Window := AWin;
  Renderer := ARen;
  EventBuf := nil;
  Width := AW;
  Height := AH;
  Title := AT;
  IsClosed := False;
  Widgets := TObjectList.Create(True);
  FocusedWidgetID := 0;
  MouseCaptureID := 0;
end;

destructor TGuiSDLWindow.Destroy;
begin
  if Assigned(Widgets) then
  begin
    Widgets.Free;
    Widgets := nil;
  end;
  if Assigned(EventBuf) then
  begin
    try FreeMem(EventBuf); except end;
    EventBuf := nil;
  end;
  inherited;
end;

constructor TGuiTextureEntry.Create(ATex: Pointer; AW, AH: Integer);
begin
  Tex := ATex;
  Width := AW;
  Height := AH;
end;

constructor TGuiPlaceholderWidget.Create(AID: Integer; AOwner: Pointer;
  AX, AY, AW, AH: Integer; AR, AG, AB, AA: UInt8);
begin
  inherited Create(AID, AOwner);
  X := AX; Y := AY; W := AW; H := AH;
  BgR := AR; BgG := AG; BgB := AB; A := AA;
end;

procedure TGuiPlaceholderWidget.Draw(GuiState: Pointer);
var
  St: TGuiSDLState;
  RectArr: array[0..3] of Int32;
begin
  if not Visible then Exit;
  St := TGuiSDLState(GuiState);
  if not Assigned(St) then Exit;
  if not Assigned(St.Renderer) then Exit;
  if not Assigned(St.pSetRenderDrawColor) then Exit;
  if not Assigned(St.pRenderFillRect) then Exit;
  St.pSetRenderDrawColor(St.Renderer, BgR, BgG, BgB, A);
  RectArr[0] := X; RectArr[1] := Y;
  RectArr[2] := W; RectArr[3] := H;
  St.pRenderFillRect(St.Renderer, @RectArr[0]);
end;

function TGuiPlaceholderWidget.HandleMouse(MX, MY, Btn: Integer;
  Down: Boolean): Boolean;
begin
  Result := False;
  if not Visible or not Enabled then Exit;
  { v1.11.16: only react to left button }
  if Btn <> 1 then Exit;
  { v1.11.16: hit-test }
  if (MX < X) or (MX >= X + W) or (MY < Y) or (MY >= Y + H) then Exit;
  { v1.11.16: on release -- increment click count (mimics onClick) }
  if not Down then
    Inc(ClickCount);
  Result := True;
end;

{ v1.11.17: keyboard events increment KeyCount for testing }
function TGuiPlaceholderWidget.HandleKey(const Key: string;
  Down: Boolean): Boolean;
begin
  Result := False;
  if not Visible or not Enabled then Exit;
  if Down then
  begin
    Inc(KeyCount);
    Result := True;
  end;
end;

function TGuiPlaceholderWidget.HandleText(const UTF8: string): Boolean;
begin
  Result := False;
  if not Visible or not Enabled then Exit;
  Inc(KeyCount);
  Result := True;
end;

{ v1.11.21: UTF-8 aware cursor helpers -- byte position of prev/next codepoint }
function Utf8PrevChar(S: string; Pos: Integer): Integer;
begin
  if Pos <= 0 then Exit(0);
  Dec(Pos);
  { skip UTF-8 continuation bytes (10xxxxxx) -- go back until start byte }
  while (Pos > 0) and ((Ord(S[Pos + 1]) and $C0) = $80) do
    Dec(Pos);
  Result := Pos;
end;

function Utf8NextChar(S: string; Pos: Integer): Integer;
begin
  if Pos >= Length(S) then Exit(Length(S));
  Inc(Pos);
  while (Pos < Length(S)) and ((Ord(S[Pos + 1]) and $C0) = $80) do
    Inc(Pos);
  Result := Pos;
end;

{ v1.11.19: forward declaration -- GuiDrawTextAt defined later }
procedure GuiDrawTextAt(St: TGuiSDLState; X, Y: Integer;
  const Text: string; R, G, B: UInt8); forward;

{ v1.11.20: forward declaration -- GuiInvokeCallback defined later }
procedure GuiInvokeCallback(Cb: TValue; CallEnv: TSymbolTable); forward;

{ v1.11.18: Button widget implementation }
{ v1.12.3: TGuiAlert implementation }
constructor TGuiAlert.Create(const ATitle, AMessage: string; AOnOK: TValue);
begin
  Title := ATitle;
  Message := AMessage;
  OnOK := AOnOK;
  OnNo := nil;
  IsConfirm := False;
  BoxW := 360; BoxH := 160;
end;

destructor TGuiAlert.Destroy;
begin
  if Assigned(OnOK) then
  begin
    OnOK.Free;
    OnOK := nil;
  end;
  if Assigned(OnNo) then
  begin
    OnNo.Free;
    OnNo := nil;
  end;
  inherited;
end;

procedure TGuiAlert.Draw(GuiState: Pointer);
var
  St: TGuiSDLState;
  RectArr: array[0..3] of Int32;
  WinW, WinH, CX, CY: Integer;
  TW, TH: Int32;
begin
  if not Assigned(GGuiSDL) then Exit;
  St := TGuiSDLState(GuiState);
  if not Assigned(St) or not Assigned(St.Renderer) then Exit;
  WinW := 800; WinH := 600;
  { Assume current window size -- use 800x600 fallback }
  CX := (WinW - BoxW) div 2;
  CY := (WinH - BoxH) div 2;
  BoxX := CX; BoxY := CY;
  OKW := 100; OKH := 32;
  if IsConfirm then
  begin
    NoW := 100; NoH := 32;
    NoX := BoxX + BoxW div 2 - NoW - 8;
    NoY := BoxY + BoxH - NoH - 16;
    OKX := BoxX + BoxW div 2 + 8;
    OKY := BoxY + BoxH - OKH - 16;
  end
  else
  begin
    OKX := BoxX + (BoxW - OKW) div 2;
    OKY := BoxY + BoxH - OKH - 16;
  end;
  { Dark overlay (approximation -- full screen 0,0,WinW,WinH) }
  if Assigned(St.pSetRenderDrawColor) and Assigned(St.pRenderFillRect) then
  begin
    St.pSetRenderDrawColor(St.Renderer, 0, 0, 0, 180);
    RectArr[0] := 0; RectArr[1] := 0;
    RectArr[2] := WinW; RectArr[3] := WinH;
    St.pRenderFillRect(St.Renderer, @RectArr[0]);
  end;
  { Box background }
  if Assigned(St.pSetRenderDrawColor) and Assigned(St.pRenderFillRect) then
  begin
    St.pSetRenderDrawColor(St.Renderer, 50, 50, 60, 255);
    RectArr[0] := BoxX; RectArr[1] := BoxY;
    RectArr[2] := BoxW; RectArr[3] := BoxH;
    St.pRenderFillRect(St.Renderer, @RectArr[0]);
  end;
  { Box border }
  if Assigned(St.pRenderDrawRect) then
  begin
    St.pSetRenderDrawColor(St.Renderer, 120, 120, 140, 255);
    RectArr[0] := BoxX; RectArr[1] := BoxY;
    RectArr[2] := BoxW; RectArr[3] := BoxH;
    St.pRenderDrawRect(St.Renderer, @RectArr[0]);
  end;
  { Title (bold-ish by placing above) }
  if (Title <> '') and Assigned(St.pTTF_SizeText) and Assigned(St.Font) then
  begin
    TW := 0; TH := 0;
    St.pTTF_SizeText(St.Font, PAnsiChar(AnsiString(Title)), @TW, @TH);
    GuiDrawTextAt(St, BoxX + (BoxW - TW) div 2, BoxY + 20, Title, 240, 240, 240);
  end;
  { Message (centered) }
  if (Message <> '') and Assigned(St.pTTF_SizeText) and Assigned(St.Font) then
  begin
    TW := 0; TH := 0;
    St.pTTF_SizeText(St.Font, PAnsiChar(AnsiString(Message)), @TW, @TH);
    GuiDrawTextAt(St, BoxX + (BoxW - TW) div 2, BoxY + 60, Message, 200, 200, 200);
  end;
  { No button (only for confirm) }
  if IsConfirm then
  begin
    if Assigned(St.pSetRenderDrawColor) and Assigned(St.pRenderFillRect) then
    begin
      St.pSetRenderDrawColor(St.Renderer, 100, 100, 110, 255);
      RectArr[0] := NoX; RectArr[1] := NoY;
      RectArr[2] := NoW; RectArr[3] := NoH;
      St.pRenderFillRect(St.Renderer, @RectArr[0]);
    end;
    if Assigned(St.pTTF_SizeText) and Assigned(St.Font) then
    begin
      TW := 0; TH := 0;
      St.pTTF_SizeText(St.Font, PAnsiChar(AnsiString('No')), @TW, @TH);
      GuiDrawTextAt(St, NoX + (NoW - TW) div 2, NoY + (NoH - TH) div 2, 'No', 255, 255, 255);
    end;
  end;
  { Yes/OK button }
  if Assigned(St.pSetRenderDrawColor) and Assigned(St.pRenderFillRect) then
  begin
    St.pSetRenderDrawColor(St.Renderer, 80, 120, 200, 255);
    RectArr[0] := OKX; RectArr[1] := OKY;
    RectArr[2] := OKW; RectArr[3] := OKH;
    St.pRenderFillRect(St.Renderer, @RectArr[0]);
  end;
  if Assigned(St.pTTF_SizeText) and Assigned(St.Font) then
  begin
    TW := 0; TH := 0;
    if IsConfirm then
    begin
      St.pTTF_SizeText(St.Font, PAnsiChar(AnsiString('Yes')), @TW, @TH);
      GuiDrawTextAt(St, OKX + (OKW - TW) div 2, OKY + (OKH - TH) div 2, 'Yes', 255, 255, 255);
    end
    else
    begin
      St.pTTF_SizeText(St.Font, PAnsiChar(AnsiString('OK')), @TW, @TH);
      GuiDrawTextAt(St, OKX + (OKW - TW) div 2, OKY + (OKH - TH) div 2, 'OK', 255, 255, 255);
    end;
  end;
end;

function TGuiAlert.HandleMouse(MX, MY, Btn: Integer; Down: Boolean): Boolean;
var
  ClickedNo: Boolean;
begin
  Result := False;
  if not Down then Exit;
  if Btn <> 1 then Exit;
  ClickedNo := IsConfirm and
    (MX >= NoX) and (MX <= NoX + NoW) and
    (MY >= NoY) and (MY <= NoY + NoH);
  if ClickedNo then
  begin
    if Assigned(OnNo) then
      GuiInvokeCallback(OnNo, GGuiPollCallEnv);
    if Assigned(GGuiSDL) then
    begin
      GGuiSDL.ActiveAlert := nil;
      Free;
    end;
    Result := True;
    Exit;
  end;
  if (MX >= OKX) and (MX <= OKX + OKW) and
     (MY >= OKY) and (MY <= OKY + OKH) then
  begin
    if Assigned(OnOK) then
      GuiInvokeCallback(OnOK, GGuiPollCallEnv);
    if Assigned(GGuiSDL) then
    begin
      GGuiSDL.ActiveAlert := nil;
      Free;
    end;
    Result := True;
  end;
end;

function TGuiAlert.HandleKey(const Key: string; Down: Boolean): Boolean;
var
  UseNo: Boolean;
begin
  Result := False;
  if not Down then Exit;
  if (Key = 'RETURN') or (Key = 'ENTER') or (Key = 'ESCAPE') then
  begin
    UseNo := IsConfirm and (Key = 'ESCAPE');
    if UseNo then
    begin
      if Assigned(OnNo) then
        GuiInvokeCallback(OnNo, GGuiPollCallEnv);
    end
    else
    begin
      if Assigned(OnOK) then
        GuiInvokeCallback(OnOK, GGuiPollCallEnv);
    end;
    if Assigned(GGuiSDL) then
    begin
      GGuiSDL.ActiveAlert := nil;
      Free;
    end;
    Result := True;
  end;
end;

constructor TGuiScrollContainer.Create(AID: Integer; AOwner: Pointer;
  AX, AY, AW, AH: Integer);
begin
  inherited Create(AID, AOwner);
  X := AX; Y := AY; W := AW; H := AH;
  Children := TList.Create;
  ScrollX := 0;
  ScrollY := 0;
  MaxScrollX := 0;
  MaxScrollY := 0;
  BgR := 0; BgG := 0; BgB := 0;
  Focusable := False;
end;

destructor TGuiScrollContainer.Destroy;
begin
  if Assigned(Children) then
  begin
    Children.Free;  { references only -- widgets owned by Window.Widgets }
    Children := nil;
  end;
  inherited;
end;

procedure TGuiScrollContainer.AddChild(C: TGuiWidget);
begin
  if not Assigned(Children) then Exit;
  if not Assigned(C) then Exit;
  C.ScrollManaged := True;  { v1.12.6: render + hit-test via container only }
  Children.Add(C);
  RecomputeBounds;  { v1.13.2: update max scroll after adding child }
end;

procedure TGuiScrollContainer.RecomputeBounds;
var
  I, ChildRight, ChildBottom, MaxR, MaxB: Integer;
  Child: TGuiWidget;
begin
  MaxR := 0;
  MaxB := 0;
  if Assigned(Children) then
    for I := 0 to Children.Count - 1 do
    begin
      Child := TGuiWidget(Children[I]);
      if not Assigned(Child) then Continue;
      ChildRight := Child.X + Child.W;
      ChildBottom := Child.Y + Child.H;
      if ChildRight > MaxR then MaxR := ChildRight;
      if ChildBottom > MaxB then MaxB := ChildBottom;
    end;
  MaxScrollX := MaxR - W;
  if MaxScrollX < 0 then MaxScrollX := 0;
  MaxScrollY := MaxB - H;
  if MaxScrollY < 0 then MaxScrollY := 0;
end;

procedure TGuiScrollContainer.ClampScroll;
begin
  if ScrollX < 0 then ScrollX := 0;
  if ScrollX > MaxScrollX then ScrollX := MaxScrollX;
  if ScrollY < 0 then ScrollY := 0;
  if ScrollY > MaxScrollY then ScrollY := MaxScrollY;
end;

procedure TGuiScrollContainer.Draw(GuiState: Pointer);
var
  St: TGuiSDLState;
  RectArr: array[0..3] of Int32;
  I, OrigX, OrigY: Integer;
  Child: TGuiWidget;
  HasClip: Boolean;
begin
  if not Visible then Exit;
  St := TGuiSDLState(GuiState);
  if not Assigned(St) or not Assigned(St.Renderer) then Exit;
  { Optional background }
  if (BgR > 0) or (BgG > 0) or (BgB > 0) then
    if Assigned(St.pSetRenderDrawColor) and Assigned(St.pRenderFillRect) then
    begin
      St.pSetRenderDrawColor(St.Renderer, BgR, BgG, BgB, 255);
      RectArr[0] := X; RectArr[1] := Y;
      RectArr[2] := W; RectArr[3] := H;
      St.pRenderFillRect(St.Renderer, @RectArr[0]);
    end;
  if (not Assigned(Children)) or (Children.Count = 0) then Exit;
  { Set clip rect to container bounds }
  HasClip := Assigned(St.pRenderSetClipRect);
  if HasClip then
  begin
    RectArr[0] := X; RectArr[1] := Y;
    RectArr[2] := W; RectArr[3] := H;
    St.pRenderSetClipRect(St.Renderer, @RectArr[0]);
  end;
  { Draw children with offset }
  for I := 0 to Children.Count - 1 do
  begin
    Child := TGuiWidget(Children[I]);
    if not Assigned(Child) then Continue;
    if not Child.Visible then Continue;
    OrigX := Child.X;
    OrigY := Child.Y;
    Child.X := Self.X + Child.X - ScrollX;
    Child.Y := Self.Y + Child.Y - ScrollY;
    try
      Child.Draw(GGuiSDL);
    finally
      Child.X := OrigX;
      Child.Y := OrigY;
    end;
  end;
  { Reset clip rect (nil = full renderer bounds) }
  if HasClip then
    St.pRenderSetClipRect(St.Renderer, nil);
end;

function TGuiScrollContainer.HandleMouse(MX, MY, Btn: Integer; Down: Boolean): Boolean;
var
  I: Integer;
  Child: TGuiWidget;
  CX, CY: Integer;
  Consumed: Boolean;
begin
  Result := False;
  if not Assigned(Children) then Exit;
  if (MX < X) or (MX > X + W) or (MY < Y) or (MY > Y + H) then Exit;
  { Translate click into container content space (account for scroll offset) }
  CX := MX - X + ScrollX;
  CY := MY - Y + ScrollY;
  { Hit-test children from top to bottom (reverse order = topmost first) }
  for I := Children.Count - 1 downto 0 do
  begin
    Child := TGuiWidget(Children[I]);
    if not Assigned(Child) then Continue;
    if not Child.Visible or not Child.Enabled then Continue;
    if (CX < Child.X) or (CX > Child.X + Child.W) or
       (CY < Child.Y) or (CY > Child.Y + Child.H) then Continue;
    { Forward event with adjusted coordinates }
    Consumed := Child.HandleMouse(CX, CY, Btn, Down);
    if Consumed then
    begin
      Result := True;
      Exit;
    end;
  end;
end;

constructor TGuiScrollBar.Create(AID: Integer; AOwner: Pointer;
  AX, AY, AW, AH: Integer; AVertical: Boolean;
  AContentSize, AViewportSize: Integer);
begin
  inherited Create(AID, AOwner);
  X := AX; Y := AY; W := AW; H := AH;
  Vertical := AVertical;
  ContentSize := AContentSize;
  ViewportSize := AViewportSize;
  Value := 0;
  Dragging := False;
  DragStartPos := 0;
  DragStartValue := 0;
  OnChange := nil;
  BgR := 40; BgG := 40; BgB := 50;
  FgR := 140; FgG := 140; FgB := 160;
  Focusable := False;
end;

destructor TGuiScrollBar.Destroy;
begin
  if Assigned(OnChange) then
  begin
    OnChange.Free;
    OnChange := nil;
  end;
  inherited;
end;

function TGuiScrollBar.MaxScroll: Integer;
begin
  Result := ContentSize - ViewportSize;
  if Result < 0 then Result := 0;
end;

function TGuiScrollBar.ThumbLen: Integer;
var TrackLen, Max: Integer;
begin
  TrackLen := H;
  if not Vertical then TrackLen := W;
  if TrackLen <= 0 then Exit(0);
  if ContentSize <= 0 then Exit(TrackLen);
  if ContentSize <= ViewportSize then Exit(TrackLen);
  Result := (TrackLen * ViewportSize) div ContentSize;
  if Result < 20 then Result := 20;
  if Result > TrackLen then Result := TrackLen;
end;

function TGuiScrollBar.ThumbPos: Integer;
var TrackLen, TLen, Max, Range: Integer;
begin
  TrackLen := H;
  if not Vertical then TrackLen := W;
  TLen := ThumbLen;
  Max := MaxScroll;
  if Max <= 0 then Exit(0);
  Range := TrackLen - TLen;
  if Range <= 0 then Exit(0);
  Result := (Range * Value) div Max;
end;

procedure TGuiScrollBar.ClampValue;
var Max: Integer;
begin
  Max := MaxScroll;
  if Value < 0 then Value := 0;
  if Value > Max then Value := Max;
end;

procedure TGuiScrollBar.Draw(GuiState: Pointer);
var
  St: TGuiSDLState;
  RectArr: array[0..3] of Int32;
  TLen, TPos: Integer;
begin
  if not Visible then Exit;
  St := TGuiSDLState(GuiState);
  if not Assigned(St) or not Assigned(St.Renderer) then Exit;
  { Track }
  if Assigned(St.pSetRenderDrawColor) and Assigned(St.pRenderFillRect) then
  begin
    St.pSetRenderDrawColor(St.Renderer, BgR, BgG, BgB, 255);
    RectArr[0] := X; RectArr[1] := Y;
    RectArr[2] := W; RectArr[3] := H;
    St.pRenderFillRect(St.Renderer, @RectArr[0]);
  end;
  TLen := ThumbLen;
  TPos := ThumbPos;
  { Thumb }
  if (TLen > 0) and Assigned(St.pSetRenderDrawColor) and Assigned(St.pRenderFillRect) then
  begin
    if Dragging then
      St.pSetRenderDrawColor(St.Renderer, 200, 200, 220, 255)
    else
      St.pSetRenderDrawColor(St.Renderer, FgR, FgG, FgB, 255);
    if Vertical then
    begin
      RectArr[0] := X; RectArr[1] := Y + TPos;
      RectArr[2] := W; RectArr[3] := TLen;
    end
    else
    begin
      RectArr[0] := X + TPos; RectArr[1] := Y;
      RectArr[2] := TLen; RectArr[3] := H;
    end;
    St.pRenderFillRect(St.Renderer, @RectArr[0]);
  end;
end;

function TGuiScrollBar.HandleMouse(MX, MY, Btn: Integer; Down: Boolean): Boolean;
var
  TLen, TPos, TrackLen, Max, Range, Pos, NewValue: Integer;
  InBounds, InThumb: Boolean;
begin
  Result := False;
  InBounds := (MX >= X) and (MX <= X + W) and (MY >= Y) and (MY <= Y + H);
  { Motion during drag -- Btn=0, Down=True }
  if Dragging and (Btn = 0) and Down then
  begin
    Max := MaxScroll;
    if Max <= 0 then Exit(False);
    TrackLen := H;
    if not Vertical then TrackLen := W;
    Range := TrackLen - ThumbLen;
    if Range <= 0 then Exit(False);
    Pos := MY - DragStartPos;
    if not Vertical then Pos := MX - DragStartPos;
    NewValue := DragStartValue + (Pos * Max) div Range;
    if NewValue < 0 then NewValue := 0;
    if NewValue > Max then NewValue := Max;
    if NewValue <> Value then
    begin
      Value := NewValue;
      if Assigned(OnChange) then
        GuiInvokeCallback(OnChange, GGuiPollCallEnv);
    end;
    Result := True;
    Exit;
  end;
  { Mouse up -- release drag }
  if Dragging and (not Down) then
  begin
    Dragging := False;
    Result := True;
    Exit;
  end;
  { Mouse down in bounds }
  if Down and (Btn = 1) and InBounds then
  begin
    TLen := ThumbLen;
    TPos := ThumbPos;
    InThumb := False;
    if Vertical then
      InThumb := (MY >= Y + TPos) and (MY <= Y + TPos + TLen)
    else
      InThumb := (MX >= X + TPos) and (MX <= X + TPos + TLen);
    if InThumb then
    begin
      Dragging := True;
      DragStartPos := MY;
      if not Vertical then DragStartPos := MX;
      DragStartValue := Value;
      Result := True;
      Exit;
    end;
    { Click on track -- jump to position }
    Max := MaxScroll;
    if Max > 0 then
    begin
      TrackLen := H;
      if not Vertical then TrackLen := W;
      Range := TrackLen - TLen;
      if Range > 0 then
      begin
        Pos := MY - Y - (TLen div 2);
        if not Vertical then Pos := MX - X - (TLen div 2);
        if Pos < 0 then Pos := 0;
        if Pos > Range then Pos := Range;
        NewValue := (Pos * Max) div Range;
        if NewValue <> Value then
        begin
          Value := NewValue;
          if Assigned(OnChange) then
            GuiInvokeCallback(OnChange, GGuiPollCallEnv);
        end;
        Result := True;
      end;
    end;
  end;
end;

constructor TGuiProgressBar.Create(AID: Integer; AOwner: Pointer;
  AX, AY, AW, AH: Integer; AInitialValue: Integer);
begin
  inherited Create(AID, AOwner);
  X := AX; Y := AY; W := AW; H := AH;
  Value := AInitialValue;
  if Value < 0 then Value := 0;
  if Value > 100 then Value := 100;
  BgR := 40; BgG := 40; BgB := 60;
  FgR := 80; FgG := 160; FgB := 240;
  Vertical := False;
  Focusable := False;
end;

procedure TGuiProgressBar.Draw(GuiState: Pointer);
var
  St: TGuiSDLState;
  RectArr: array[0..3] of Int32;
  FillW, FillH: Integer;
begin
  if not Visible then Exit;
  St := TGuiSDLState(GuiState);
  if not Assigned(St) then Exit;
  if not Assigned(St.Renderer) then Exit;
  { Track background }
  if Assigned(St.pSetRenderDrawColor) and Assigned(St.pRenderFillRect) then
  begin
    St.pSetRenderDrawColor(St.Renderer, BgR, BgG, BgB, 255);
    RectArr[0] := X; RectArr[1] := Y;
    RectArr[2] := W; RectArr[3] := H;
    St.pRenderFillRect(St.Renderer, @RectArr[0]);
  end;
  { Fill proportional — v1.13.1: horizontal or vertical }
  if Vertical then
  begin
    FillH := (H * Value) div 100;
    if FillH > 0 then
      if Assigned(St.pSetRenderDrawColor) and Assigned(St.pRenderFillRect) then
      begin
        St.pSetRenderDrawColor(St.Renderer, FgR, FgG, FgB, 255);
        RectArr[0] := X; RectArr[1] := Y + H - FillH;
        RectArr[2] := W; RectArr[3] := FillH;
        St.pRenderFillRect(St.Renderer, @RectArr[0]);
      end;
  end
  else
  begin
    FillW := (W * Value) div 100;
    if FillW > 0 then
      if Assigned(St.pSetRenderDrawColor) and Assigned(St.pRenderFillRect) then
      begin
        St.pSetRenderDrawColor(St.Renderer, FgR, FgG, FgB, 255);
        RectArr[0] := X; RectArr[1] := Y;
        RectArr[2] := FillW; RectArr[3] := H;
        St.pRenderFillRect(St.Renderer, @RectArr[0]);
      end;
  end;
  { Border }
  if Assigned(St.pRenderDrawRect) then
  begin
    St.pSetRenderDrawColor(St.Renderer, BgR div 2, BgG div 2, BgB div 2, 255);
    RectArr[0] := X; RectArr[1] := Y;
    RectArr[2] := W; RectArr[3] := H;
    St.pRenderDrawRect(St.Renderer, @RectArr[0]);
  end;
end;

constructor TGuiLabel.Create(AID: Integer; AOwner: Pointer;
  AX, AY, AW, AH: Integer; const ACaption: string; AAlign: Integer);
begin
  inherited Create(AID, AOwner);
  X := AX; Y := AY; W := AW; H := AH;
  Caption := ACaption;
  Align := AAlign;
  BgR := 0; BgG := 0; BgB := 0;
  FgR := 240; FgG := 240; FgB := 240;
  Focusable := False;
end;

procedure TGuiLabel.Draw(GuiState: Pointer);
var
  St: TGuiSDLState;
  TW, TH: Int32;
  DrawX, DrawY: Integer;
  RectArr: array[0..3] of Int32;
begin
  if not Visible then Exit;
  St := TGuiSDLState(GuiState);
  if not Assigned(St) then Exit;
  if not Assigned(St.Renderer) then Exit;
  { Optional background (only if explicitly set) }
  if (BgR > 0) or (BgG > 0) or (BgB > 0) then
  begin
    if Assigned(St.pSetRenderDrawColor) and Assigned(St.pRenderFillRect) then
    begin
      St.pSetRenderDrawColor(St.Renderer, BgR, BgG, BgB, 255);
      RectArr[0] := X; RectArr[1] := Y;
      RectArr[2] := W; RectArr[3] := H;
      St.pRenderFillRect(St.Renderer, @RectArr[0]);
    end;
  end;
  if Caption = '' then Exit;
  if not Assigned(St.pTTF_SizeText) or not Assigned(St.Font) then Exit;
  TW := 0; TH := 0;
  St.pTTF_SizeText(St.Font, PAnsiChar(AnsiString(Caption)), @TW, @TH);
  if (TW <= 0) or (TH <= 0) then Exit;
  case Align of
    1: begin DrawX := X + (W - TW) div 2; DrawY := Y + (H - TH) div 2; end;
    2: begin DrawX := X + W - TW - 4; DrawY := Y + (H - TH) div 2; end;
    else begin DrawX := X + 4; DrawY := Y + (H - TH) div 2; end;
  end;
  GuiDrawTextAt(St, DrawX, DrawY, Caption, FgR, FgG, FgB);
end;

constructor TGuiButton.Create(AID: Integer; AOwner: Pointer;
  AX, AY, AW, AH: Integer; const ACaption: string;
  AR, AG, AB: UInt8);
begin
  inherited Create(AID, AOwner);
  X := AX; Y := AY; W := AW; H := AH;
  Caption := ACaption;
  BgR := AR; BgG := AG; BgB := AB;
  Pressed := False;
  OnClick := nil;
end;

destructor TGuiButton.Destroy;
begin
  if Assigned(OnClick) then
  begin
    OnClick.Free;
    OnClick := nil;
  end;
  inherited;
end;

procedure TGuiButton.Draw(GuiState: Pointer);
var
  St: TGuiSDLState;
  RectArr: array[0..3] of Int32;
  CR, CG, CB: UInt8;
  TW, TH: Int32;
begin
  if not Visible then Exit;
  St := TGuiSDLState(GuiState);
  if not Assigned(St) then Exit;
  if not Assigned(St.Renderer) then Exit;
  { v1.11.18: state-based background color }
  if Pressed then
  begin
    CR := BgR div 2; CG := BgG div 2; CB := BgB div 2;
  end
  else if Hovered then
  begin
    CR := UInt8((Integer(BgR) + 255) div 2);
    CG := UInt8((Integer(BgG) + 255) div 2);
    CB := UInt8((Integer(BgB) + 255) div 2);
  end
  else
  begin
    CR := BgR; CG := BgG; CB := BgB;
  end;
  { v1.11.18: fill background }
  if Assigned(St.pSetRenderDrawColor) and Assigned(St.pRenderFillRect) then
  begin
    St.pSetRenderDrawColor(St.Renderer, CR, CG, CB, 255);
    RectArr[0] := X; RectArr[1] := Y;
    RectArr[2] := W; RectArr[3] := H;
    St.pRenderFillRect(St.Renderer, @RectArr[0]);
  end;
  { v1.11.18: border (darker) }
  if Assigned(St.pRenderDrawRect) then
  begin
    St.pSetRenderDrawColor(St.Renderer, CR div 2, CG div 2, CB div 2, 255);
    RectArr[0] := X; RectArr[1] := Y;
    RectArr[2] := W; RectArr[3] := H;
    St.pRenderDrawRect(St.Renderer, @RectArr[0]);
  end;
  { v1.11.24: focus indicator (brighter border when focused) }
  if Focused and Assigned(St.pRenderDrawRect) then
  begin
    St.pSetRenderDrawColor(St.Renderer, 255, 200, 50, 255);
    RectArr[0] := X - 1; RectArr[1] := Y - 1;
    RectArr[2] := W + 2; RectArr[3] := H + 2;
    St.pRenderDrawRect(St.Renderer, @RectArr[0]);
  end;
  { v1.11.19: centered caption }
  if Caption <> '' then
  begin
    if Assigned(St.pTTF_SizeText) and Assigned(St.Font) then
    begin
      TW := 0; TH := 0;
      St.pTTF_SizeText(St.Font, PAnsiChar(AnsiString(Caption)), @TW, @TH);
      if (TW > 0) and (TH > 0) then
        GuiDrawTextAt(St, X + (W - TW) div 2, Y + (H - TH) div 2,
          Caption, FgR, FgG, FgB);
    end;
  end;
end;

function TGuiButton.HandleMouse(MX, MY, Btn: Integer; Down: Boolean): Boolean;
begin
  Result := False;
  if not Visible or not Enabled then Exit;
  if Btn <> 1 then Exit;
  { v1.11.18: hit-test }
  if (MX >= X) and (MX < X + W) and (MY >= Y) and (MY < Y + H) then
  begin
    if Down then
    begin
      Pressed := True;
      Result := True;
    end
    else
    begin
      { v1.11.18: release within bounds = click }
      if Pressed then
      begin
        Inc(ClickCount);
        Pressed := False;
        Result := True;
        { v1.11.20: invoke onClick callback if set }
        if Assigned(OnClick) then
          GuiInvokeCallback(OnClick, GGuiPollCallEnv);
      end;
    end;
  end
  else
  begin
    { v1.11.18: release outside = cancel }
    if not Down then
      Pressed := False;
  end;
end;

function TGuiButton.HandleKey(const Key: string; Down: Boolean): Boolean;
begin
  Result := False;
  if not Visible or not Enabled then Exit;
  if not Down then Exit;
  { v1.11.18: Enter/Space activate when focused }
  if (Key = 'ENTER') or (Key = 'SPACE') then
  begin
    Inc(ClickCount);
    Inc(KeyCount);
    Result := True;
    { v1.11.20: invoke onClick callback if set }
    if Assigned(OnClick) then
      GuiInvokeCallback(OnClick, GGuiPollCallEnv);
  end;
end;

{ v1.11.24: cursor byte position from click X coordinate (scan prefix widths) }
function GuiEditCursorFromX(St: TGuiSDLState; Edit: TGuiEdit;
  MX: Integer): Integer;
var
  TargetX, PrefixW, PrefixH, BestDist, Dist, Pos: Integer;
begin
  Result := 0;
  if not Assigned(St) or not Assigned(Edit) then Exit;
  if not Assigned(St.pTTF_SizeText) or not Assigned(St.Font) then Exit;
  TargetX := MX - Edit.X - 4;
  if TargetX <= 0 then Exit(0);
  BestDist := TargetX;
  Pos := 0;
  while Pos < Length(Edit.EditText) do
  begin
    Pos := Utf8NextChar(Edit.EditText, Pos);
    PrefixW := 0; PrefixH := 0;
    St.pTTF_SizeText(St.Font,
      PAnsiChar(AnsiString(Copy(Edit.EditText, 1, Pos))),
      @PrefixW, @PrefixH);
    Dist := Abs(PrefixW - TargetX);
    if Dist < BestDist then
    begin
      BestDist := Dist;
      Result := Pos;
    end
    else
      Break;
  end;
end;
//batas
{ v1.11.25: selection helpers }
function GuiEditSelStart(E: TGuiEdit): Integer;
begin
  if E.SelAnchor < 0 then Exit(-1);
  if E.SelAnchor <= E.CursorPos then Result := E.SelAnchor
  else Result := E.CursorPos;
end;

function GuiEditSelEnd(E: TGuiEdit): Integer;
begin
  if E.SelAnchor < 0 then Exit(-1);
  if E.SelAnchor <= E.CursorPos then Result := E.CursorPos
  else Result := E.SelAnchor;
end;

function GuiEditHasSelection(E: TGuiEdit): Boolean;
begin
  Result := (E.SelAnchor >= 0) and (E.SelAnchor <> E.CursorPos);
end;

procedure GuiEditDeleteSelection(E: TGuiEdit);
var
  S, En: Integer;
begin
  if not GuiEditHasSelection(E) then Exit;
  S := GuiEditSelStart(E);
  En := GuiEditSelEnd(E);
  E.EditText := Copy(E.EditText, 1, S) +
                Copy(E.EditText, En + 1, Length(E.EditText) - En);
  E.CursorPos := S;
  E.SelAnchor := -1;
end;

{ v1.11.26: clipboard helpers }
function GuiClipboardGet(St: TGuiSDLState): string;
var
  P: PAnsiChar;
  S: string;
  I: Integer;
begin
  Result := '';
  if not Assigned(St) then Exit;
  if not Assigned(St.pGetClipboardText) then Exit;
  P := St.pGetClipboardText();
  if not Assigned(P) then Exit;
  try
    S := '';
    I := 0;
    while P[I] <> #0 do
    begin
      S := S + P[I];
      Inc(I);
      if I > 1048576 then Break;
    end;
    Result := S;
  finally
    if Assigned(St.pSDLFree) then St.pSDLFree(P);
  end;
end;

function GuiClipboardSet(St: TGuiSDLState; const S: string): Boolean;
begin
  Result := False;
  if not Assigned(St) then Exit;
  if not Assigned(St.pSetClipboardText) then Exit;
  try
    St.pSetClipboardText(PAnsiChar(AnsiString(S)));
    Result := True;
  except
    Result := False;
  end;
end;

{ v1.11.21: Edit widget implementation (Phase 4a) }
constructor TGuiEdit.Create(AID: Integer; AOwner: Pointer;
  AX, AY, AW: Integer; const AInitial: string;
  ABgR, ABgG, ABgB: UInt8);
begin
  inherited Create(AID, AOwner);
  X := AX; Y := AY; W := AW; H := 30;
  EditText := AInitial;
  CursorPos := Length(AInitial);
  SelAnchor := -1;
  BgR := ABgR; BgG := ABgG; BgB := ABgB;
  Focusable := True;
  FontHeight := 0;
end;

procedure TGuiEdit.Draw(GuiState: Pointer);
var
  St: TGuiSDLState;
  RectArr: array[0..3] of Int32;
  PrefixW, PrefixH: Int32;
  SelS, SelE, WStart, WEnd: Integer;
  WW, HH: Int32;
  TextY: Integer;
begin
  if not Visible then Exit;
  St := TGuiSDLState(GuiState);
  if not Assigned(St) then Exit;
  if not Assigned(St.Renderer) then Exit;
  { v1.11.30: measure font height once for cursor + text alignment }
  if (FontHeight <= 0) and Assigned(St.pTTF_SizeText) and Assigned(St.Font) then
  begin
    WW := 0; HH := 0;
    St.pTTF_SizeText(St.Font, 'Ag', @WW, @HH);
    if HH > 0 then FontHeight := HH;
  end;
  { v1.11.21: background }
  if Assigned(St.pSetRenderDrawColor) and Assigned(St.pRenderFillRect) then
  begin
    St.pSetRenderDrawColor(St.Renderer, BgR, BgG, BgB, 255);
    RectArr[0] := X; RectArr[1] := Y;
    RectArr[2] := W; RectArr[3] := H;
    St.pRenderFillRect(St.Renderer, @RectArr[0]);
  end;
  { v1.11.21: border }
  if Assigned(St.pRenderDrawRect) then
  begin
    St.pSetRenderDrawColor(St.Renderer, 100, 100, 100, 255);
    RectArr[0] := X; RectArr[1] := Y;
    RectArr[2] := W; RectArr[3] := H;
    St.pRenderDrawRect(St.Renderer, @RectArr[0]);
  end;
  { v1.11.25: selection highlight (before text, so text draws on top) }
  if GuiEditHasSelection(Self) and Assigned(St.pTTF_SizeText)
     and Assigned(St.Font) and Assigned(St.pRenderFillRect) then
  begin
    SelS := GuiEditSelStart(Self);
    SelE := GuiEditSelEnd(Self);
    WStart := 0; WEnd := 0;
    WW := 0; HH := 0;
    if SelS > 0 then
      St.pTTF_SizeText(St.Font,
        PAnsiChar(AnsiString(Copy(EditText, 1, SelS))), @WStart, @HH);
    if SelE > 0 then
      St.pTTF_SizeText(St.Font,
        PAnsiChar(AnsiString(Copy(EditText, 1, SelE))), @WEnd, @HH);
    St.pSetRenderDrawColor(St.Renderer, 50, 100, 180, 255);
    RectArr[0] := X + 4 + WStart; RectArr[1] := Y + 4;
    RectArr[2] := WEnd - WStart; RectArr[3] := H - 8;
    if RectArr[2] > 0 then
      St.pRenderFillRect(St.Renderer, @RectArr[0]);
  end;
  { v1.11.30: text -- vertical center using measured glyph height }
  if EditText <> '' then
  begin
    if FontHeight > 0 then
    begin
      TextY := Y + (H - FontHeight) div 2;
      if TextY < Y then TextY := Y;
    end
    else
      TextY := Y + 6;
    GuiDrawTextAt(St, X + 4, TextY, EditText, FgR, FgG, FgB);
  end;
  { v1.11.24: cursor visible only when focused }
  if Focused and Assigned(St.pRenderFillRect) and Assigned(St.pTTF_SizeText)
     and Assigned(St.Font) then
  begin
    PrefixW := 0; PrefixH := 0;
    if CursorPos > 0 then
      St.pTTF_SizeText(St.Font,
        PAnsiChar(AnsiString(Copy(EditText, 1, CursorPos))),
        @PrefixW, @PrefixH);
    St.pSetRenderDrawColor(St.Renderer, 255, 255, 255, 255);
    RectArr[0] := X + 4 + PrefixW;
    if FontHeight > 0 then
    begin
      RectArr[1] := Y + (H - FontHeight) div 2;
      if RectArr[1] < Y then RectArr[1] := Y;
      RectArr[2] := 2;
      RectArr[3] := FontHeight;
      if RectArr[1] + RectArr[3] > Y + H then
        RectArr[3] := Y + H - RectArr[1];
      if RectArr[3] < 1 then RectArr[3] := 1;
    end
    else
    begin
      RectArr[1] := Y + 4;
      RectArr[2] := 2;
      RectArr[3] := H - 8;
    end;
    St.pRenderFillRect(St.Renderer, @RectArr[0]);
  end;
end;

function TGuiEdit.HandleText(const UTF8: string): Boolean;
begin
  Result := False;
  if not Visible or not Enabled then Exit;
  if UTF8 = '' then Exit;
  { v1.11.26: skip text input when Ctrl held (Ctrl+C/V/X/A handled in HandleKey) }
  if Assigned(GGuiSDL) then
    if (GGuiSDL.ModState and KMOD_CTRL) <> 0 then Exit;
  { v1.11.25: if selection exists, delete it first }
  if GuiEditHasSelection(Self) then
    GuiEditDeleteSelection(Self);
  { v1.11.21: insert at cursor, advance by UTF-8 length }
  EditText := Copy(EditText, 1, CursorPos) + UTF8 +
              Copy(EditText, CursorPos + 1, Length(EditText) - CursorPos);
  Inc(CursorPos, Length(UTF8));
  Inc(KeyCount);
  Result := True;
end;

function TGuiEdit.HandleKey(const Key: string; Down: Boolean): Boolean;
var
  PrevPos: Integer;
  NextPos: Integer;
  ShiftHeld: Boolean;
  CtrlHeld: Boolean;
  SelS, SelE: Integer;
  ClipStr: string;
begin
  Result := False;
  if not Visible or not Enabled then Exit;
  if not Down then Exit;
  { v1.11.25: shift modifier check }
  ShiftHeld := False;
  CtrlHeld := False;
  if Assigned(GGuiSDL) then
  begin
    ShiftHeld := (GGuiSDL.ModState and KMOD_SHIFT) <> 0;
    CtrlHeld := (GGuiSDL.ModState and KMOD_CTRL) <> 0;
  end;
  { v1.11.26: Ctrl+A/C/X/V clipboard shortcuts }
  if CtrlHeld then
  begin
    if Key = 'A' then
    begin
      SelAnchor := 0;
      CursorPos := Length(EditText);
      Result := True;
      Exit;
    end;
    if Key = 'C' then
    begin
      if GuiEditHasSelection(Self) then
      begin
        SelS := GuiEditSelStart(Self);
        SelE := GuiEditSelEnd(Self);
        ClipStr := Copy(EditText, SelS + 1, SelE - SelS);
        GuiClipboardSet(GGuiSDL, ClipStr);
      end;
      Result := True;
      Exit;
    end;
    if Key = 'X' then
    begin
      if GuiEditHasSelection(Self) then
      begin
        SelS := GuiEditSelStart(Self);
        SelE := GuiEditSelEnd(Self);
        ClipStr := Copy(EditText, SelS + 1, SelE - SelS);
        GuiClipboardSet(GGuiSDL, ClipStr);
        GuiEditDeleteSelection(Self);
        Inc(KeyCount);
      end;
      Result := True;
      Exit;
    end;
    if Key = 'V' then
    begin
      ClipStr := GuiClipboardGet(GGuiSDL);
      if ClipStr <> '' then
      begin
        if GuiEditHasSelection(Self) then
          GuiEditDeleteSelection(Self);
        EditText := Copy(EditText, 1, CursorPos) + ClipStr +
                    Copy(EditText, CursorPos + 1, Length(EditText) - CursorPos);
        Inc(CursorPos, Length(ClipStr));
        Inc(KeyCount);
      end;
      Result := True;
      Exit;
    end;
  end;
  { v1.11.21: BACKSPACE -- delete previous UTF-8 char or selection }
  if Key = 'BACKSPACE' then
  begin
    if GuiEditHasSelection(Self) then
    begin
      GuiEditDeleteSelection(Self);
      Inc(KeyCount);
      Result := True;
    end
    else if CursorPos > 0 then
    begin
      PrevPos := Utf8PrevChar(EditText, CursorPos);
      EditText := Copy(EditText, 1, PrevPos) +
                  Copy(EditText, CursorPos + 1, Length(EditText) - CursorPos);
      CursorPos := PrevPos;
      Inc(KeyCount);
      Result := True;
    end;
    Exit;
  end;
  { v1.11.21: LEFT -- move cursor back or extend selection }
  if Key = 'LEFT' then
  begin
    if ShiftHeld and (SelAnchor < 0) then
      SelAnchor := CursorPos;
    if not ShiftHeld then
      SelAnchor := -1;
    CursorPos := Utf8PrevChar(EditText, CursorPos);
    Result := True;
    Exit;
  end;
  { v1.11.21: RIGHT -- move cursor forward or extend selection }
  if Key = 'RIGHT' then
  begin
    if ShiftHeld and (SelAnchor < 0) then
      SelAnchor := CursorPos;
    if not ShiftHeld then
      SelAnchor := -1;
    CursorPos := Utf8NextChar(EditText, CursorPos);
    Result := True;
    Exit;
  end;
  { v1.11.24: DELETE -- delete codepoint AFTER cursor or selection }
  if Key = 'DELETE' then
  begin
    if GuiEditHasSelection(Self) then
    begin
      GuiEditDeleteSelection(Self);
      Inc(KeyCount);
      Result := True;
    end
    else if CursorPos < Length(EditText) then
    begin
      NextPos := Utf8NextChar(EditText, CursorPos);
      EditText := Copy(EditText, 1, CursorPos) +
                  Copy(EditText, NextPos + 1, Length(EditText) - NextPos);
      Inc(KeyCount);
      Result := True;
    end;
    Exit;
  end;
  { v1.11.24: HOME -- cursor to start or extend to start }
  if Key = 'HOME' then
  begin
    if ShiftHeld and (SelAnchor < 0) then
      SelAnchor := CursorPos;
    if not ShiftHeld then
      SelAnchor := -1;
    CursorPos := 0;
    Result := True;
    Exit;
  end;
  { v1.11.24: END -- cursor to end or extend to end }
  if Key = 'END' then
  begin
    if ShiftHeld and (SelAnchor < 0) then
      SelAnchor := CursorPos;
    if not ShiftHeld then
      SelAnchor := -1;
    CursorPos := Length(EditText);
    Result := True;
    Exit;
  end;
end;

function TGuiEdit.HandleMouse(MX, MY, Btn: Integer; Down: Boolean): Boolean;
var
  NewPos: Integer;
begin
  Result := False;
  if not Visible or not Enabled then Exit;
  { v1.11.41: drag motion (Btn=0, Down=True from SDL_MOUSEMOTION via capture) }
  if (Btn = 0) and Down then
  begin
    if not DragActive then Exit;
    if Assigned(GGuiSDL) then
    begin
      NewPos := GuiEditCursorFromX(GGuiSDL, Self, MX);
      if NewPos <> CursorPos then
      begin
        CursorPos := NewPos;
        Result := True;
      end;
    end;
    Exit;
  end;
  if Btn <> 1 then Exit;
  if (MX < X) or (MX >= X + W) or (MY < Y) or (MY >= Y + H) then Exit;
  if Down then
  begin
    if Assigned(GGuiSDL) then
    begin
      NewPos := GuiEditCursorFromX(GGuiSDL, Self, MX);
      CursorPos := NewPos;
      SelAnchor := NewPos;   // v1.11.41: anchor for drag selection
      DragActive := True;
    end;
    Result := True;
  end
  else
  begin
    DragActive := False;
    Result := True;
  end;
end;

{ v1.11.28: Memo selection helpers }
function MemoPosLess(L1, C1, L2, C2: Integer): Boolean;
begin
  if L1 < L2 then Exit(True);
  if L1 > L2 then Exit(False);
  Result := C1 < C2;
end;

function MemoHasSelection(M: TGuiMemo): Boolean;
begin
  Result := (M.SelAnchorLine >= 0) and
            ((M.SelAnchorLine <> M.CursorLine) or (M.SelAnchorCol <> M.CursorCol));
end;

procedure MemoSelRange(M: TGuiMemo; out SLine, SCol, ELine, ECol: Integer);
begin
  if MemoPosLess(M.SelAnchorLine, M.SelAnchorCol, M.CursorLine, M.CursorCol) then
  begin
    SLine := M.SelAnchorLine; SCol := M.SelAnchorCol;
    ELine := M.CursorLine; ECol := M.CursorCol;
  end else
  begin
    SLine := M.CursorLine; SCol := M.CursorCol;
    ELine := M.SelAnchorLine; ECol := M.SelAnchorCol;
  end;
end;

procedure MemoClearSelection(M: TGuiMemo);
begin
  M.SelAnchorLine := -1;
  M.SelAnchorCol := -1;
end;

function MemoGetSelectionText(M: TGuiMemo): string;
var
  SLine, SCol, ELine, ECol, I: Integer;
  LineStr: string;
begin
  Result := '';
  if not MemoHasSelection(M) then Exit;
  MemoSelRange(M, SLine, SCol, ELine, ECol);
  if SLine = ELine then
  begin
    Result := Copy(M.Lines[SLine], SCol + 1, ECol - SCol);
    Exit;
  end;
  Result := Copy(M.Lines[SLine], SCol + 1, Length(M.Lines[SLine]) - SCol);
  for I := SLine + 1 to ELine - 1 do
    Result := Result + #10 + M.Lines[I];
  Result := Result + #10 + Copy(M.Lines[ELine], 1, ECol);
end;

procedure MemoDeleteSelection(M: TGuiMemo);
var
  SLine, SCol, ELine, ECol, I: Integer;
  NewLine: string;
begin
  if not MemoHasSelection(M) then Exit;
  MemoSelRange(M, SLine, SCol, ELine, ECol);
  NewLine := Copy(M.Lines[SLine], 1, SCol) + Copy(M.Lines[ELine], ECol + 1, Length(M.Lines[ELine]) - ECol);
  M.Lines[SLine] := NewLine;
  if ELine > SLine then
  begin
    I := ELine;
    while I > SLine do
    begin
      M.Lines.Delete(I);
      Dec(I);
    end;
  end;
  M.CursorLine := SLine;
  M.CursorCol := SCol;
  MemoClearSelection(M);
end;

{ v1.11.27: Memo widget implementation (Phase 5a) }
constructor TGuiMemo.Create(AID: Integer; AOwner: Pointer;
  AX, AY, AW, AH: Integer; const AInitial: string;
  ABgR, ABgG, ABgB: UInt8);
begin
  inherited Create(AID, AOwner);
  X := AX; Y := AY; W := AW; H := AH;
  Lines := TStringList.Create;
  Lines.SkipLastLineBreak := True;
  SplitFromText(AInitial);
  CursorLine := Lines.Count - 1;
  CursorCol := Length(Lines[CursorLine]);
  ScrollTop := 0;
  BgR := ABgR; BgG := ABgG; BgB := ABgB;
  LineHeight := 20;
  FontHeight := 0;
  LineSpacing := 4;
  PadTop := 4;
  PadBottom := 4;
  PadLeft := 4;
  Focusable := True;
  SelAnchorLine := -1;
  SelAnchorCol := -1;
  WrapEnabled := False;
  VisualLines := TStringList.Create;
  VisualLines.SkipLastLineBreak := True;
  VisualToLogical := TList.Create;
  VisualStartCol := TList.Create;
  LineNumbersEnabled := False;
  GutterWidth := 50;
  ScrollBarWidth := 12;
  DraggingScroll := False;
  DragStartY := 0;
  DragStartTop := 0;
end;

destructor TGuiMemo.Destroy;
begin
  if Assigned(Lines) then Lines.Free;
  if Assigned(VisualLines) then VisualLines.Free;
  if Assigned(VisualToLogical) then VisualToLogical.Free;
  if Assigned(VisualStartCol) then VisualStartCol.Free;
  inherited;
end;

procedure TGuiMemo.SplitFromText(const S: string);
var
  I, Start: Integer;
begin
  Lines.Clear;
  if S = '' then
  begin
    Lines.Add('');
    Exit;
  end;
  Start := 1;
  for I := 1 to Length(S) do
  begin
    if S[I] = #10 then
    begin
      Lines.Add(Copy(S, Start, I - Start));
      Start := I + 1;
    end;
  end;
  if Start <= Length(S) then
    Lines.Add(Copy(S, Start, Length(S) - Start + 1))
  else
    Lines.Add('');
end;

function TGuiMemo.JoinToText: string;
var
  I: Integer;
begin
  Result := '';
  if Lines.Count = 0 then Exit;
  Result := Lines[0];
  for I := 1 to Lines.Count - 1 do
    Result := Result + #10 + Lines[I];
end;

function TGuiMemo.VisibleLineCount: Integer;
begin
  if LineHeight <= 0 then Exit(1);
  { v1.11.30: use PadTop + PadBottom instead of hardcoded 8 }
  Result := (H - PadTop - PadBottom) div LineHeight;
  if Result < 1 then Result := 1;
end;

{ v1.11.31: total visual line count (used by scrollbar in 5c-3b) }
function TGuiMemo.VisualLineCount: Integer;
begin
  if Assigned(VisualLines) then
    Result := VisualLines.Count
  else
    Result := Lines.Count;
end;

procedure TGuiMemo.EnsureCursorVisible;
var
  VC: Integer;
begin
  VC := VisibleLineCount;
  if CursorLine < ScrollTop then
    ScrollTop := CursorLine
  else if CursorLine >= ScrollTop + VC then
    ScrollTop := CursorLine - VC + 1;
  if ScrollTop < 0 then ScrollTop := 0;
end;

function TGuiMemo.HandleText(const UTF8: string): Boolean;
var
  L, S: string;
begin
  Result := False;
  if not Visible or not Enabled then Exit;
  if UTF8 = '' then Exit;
  { v1.11.27: Ctrl guard (matches Edit) }
  if Assigned(GGuiSDL) then
    if (GGuiSDL.ModState and KMOD_CTRL) <> 0 then Exit;
  { v1.11.28: if selection, delete it before insert }
  if MemoHasSelection(Self) then
    MemoDeleteSelection(Self);
  if (CursorLine < 0) or (CursorLine >= Lines.Count) then Exit;
  L := Lines[CursorLine];
  S := Copy(L, 1, CursorCol) + UTF8 +
       Copy(L, CursorCol + 1, Length(L) - CursorCol);
  Lines[CursorLine] := S;
  Inc(CursorCol, Length(UTF8));
  Inc(KeyCount);
  Result := True;
end;

function TGuiMemo.HandleKey(const Key: string; Down: Boolean): Boolean;
var
  L, NextL, ClipStr, PasteLine: string;
  PrevCol, NextCol, PasteStart: Integer;
  ShiftHeld, CtrlHeld: Boolean;
  I: Integer;
begin
  Result := False;
  if not Visible or not Enabled then Exit;
  if not Down then Exit;
  if (CursorLine < 0) or (CursorLine >= Lines.Count) then Exit;
  ShiftHeld := False;
  CtrlHeld := False;
  if Assigned(GGuiSDL) then
  begin
    ShiftHeld := (GGuiSDL.ModState and KMOD_SHIFT) <> 0;
    CtrlHeld := (GGuiSDL.ModState and KMOD_CTRL) <> 0;
  end;
  { v1.11.28: Ctrl+A/C/X/V shortcuts }
  if CtrlHeld then
  begin
    if Key = 'A' then
    begin
      SelAnchorLine := 0;
      SelAnchorCol := 0;
      CursorLine := Lines.Count - 1;
      CursorCol := Length(Lines[CursorLine]);
      EnsureCursorVisible;
      Result := True;
      Exit;
    end;
    if Key = 'C' then
    begin
      if MemoHasSelection(Self) then
        GuiClipboardSet(GGuiSDL, MemoGetSelectionText(Self));
      Result := True;
      Exit;
    end;
    if Key = 'X' then
    begin
      if MemoHasSelection(Self) then
      begin
        GuiClipboardSet(GGuiSDL, MemoGetSelectionText(Self));
        MemoDeleteSelection(Self);
        EnsureCursorVisible;
        Inc(KeyCount);
      end;
      Result := True;
      Exit;
    end;
    if Key = 'V' then
    begin
      ClipStr := GuiClipboardGet(GGuiSDL);
      if ClipStr <> '' then
      begin
        if MemoHasSelection(Self) then
          MemoDeleteSelection(Self);
        L := Lines[CursorLine];
        NextL := Copy(L, CursorCol + 1, Length(L) - CursorCol);
        Lines[CursorLine] := Copy(L, 1, CursorCol);
        PasteStart := 1;
        for I := 1 to Length(ClipStr) do
        begin
          if ClipStr[I] = #10 then
          begin
            PasteLine := Copy(ClipStr, PasteStart, I - PasteStart);
            Lines.Insert(CursorLine + 1, PasteLine);
            Inc(CursorLine);
            CursorCol := Length(PasteLine);
            PasteStart := I + 1;
          end;
        end;
        PasteLine := Copy(ClipStr, PasteStart, Length(ClipStr) - PasteStart + 1);
        if PasteLine <> '' then
        begin
          Lines[CursorLine] := Lines[CursorLine] + PasteLine;
          Inc(CursorCol, Length(PasteLine));
        end;
        Lines[CursorLine] := Lines[CursorLine] + NextL;
        EnsureCursorVisible;
        Inc(KeyCount);
      end;
      Result := True;
      Exit;
    end;
  end;
  { v1.11.27: ENTER -- split line at cursor }
  if Key = 'ENTER' then
  begin
    L := Lines[CursorLine];
    NextL := Copy(L, CursorCol + 1, Length(L) - CursorCol);
    Lines[CursorLine] := Copy(L, 1, CursorCol);
    Lines.Insert(CursorLine + 1, NextL);
    Inc(CursorLine);
    CursorCol := 0;
    EnsureCursorVisible;
    Inc(KeyCount);
    Result := True;
    Exit;
  end;
  { v1.11.27: BACKSPACE (v1.11.28: deletes selection if exists) }
  if Key = 'BACKSPACE' then
  begin
    if MemoHasSelection(Self) then
    begin
      MemoDeleteSelection(Self);
      EnsureCursorVisible;
      Inc(KeyCount);
      Result := True;
      Exit;
    end;
    if CursorCol > 0 then
    begin
      L := Lines[CursorLine];
      PrevCol := Utf8PrevChar(L, CursorCol);
      Lines[CursorLine] := Copy(L, 1, PrevCol) + Copy(L, CursorCol + 1, Length(L) - CursorCol);
      CursorCol := PrevCol;
      Inc(KeyCount);
      Result := True;
    end
    else if CursorLine > 0 then
    begin
      L := Lines[CursorLine];
      Dec(CursorLine);
      CursorCol := Length(Lines[CursorLine]);
      Lines[CursorLine] := Lines[CursorLine] + L;
      Lines.Delete(CursorLine + 1);
      EnsureCursorVisible;
      Inc(KeyCount);
      Result := True;
    end;
    Exit;
  end;
  { v1.11.27: DELETE (v1.11.28: deletes selection if exists) }
  if Key = 'DELETE' then
  begin
    if MemoHasSelection(Self) then
    begin
      MemoDeleteSelection(Self);
      EnsureCursorVisible;
      Inc(KeyCount);
      Result := True;
      Exit;
    end;
    L := Lines[CursorLine];
    if CursorCol < Length(L) then
    begin
      NextCol := Utf8NextChar(L, CursorCol);
      Lines[CursorLine] := Copy(L, 1, CursorCol) + Copy(L, NextCol + 1, Length(L) - NextCol);
      Inc(KeyCount);
      Result := True;
    end
    else if CursorLine < Lines.Count - 1 then
    begin
      Lines[CursorLine] := L + Lines[CursorLine + 1];
      Lines.Delete(CursorLine + 1);
      Inc(KeyCount);
      Result := True;
    end;
    Exit;
  end;
  { v1.11.27: LEFT -- prev char or wrap (v1.11.28: SHIFT extends) }
  if Key = 'LEFT' then
  begin
    if not ShiftHeld then
      MemoClearSelection(Self)
    else if not MemoHasSelection(Self) then
    begin
      SelAnchorLine := CursorLine;
      SelAnchorCol := CursorCol;
    end;
    if CursorCol > 0 then
      CursorCol := Utf8PrevChar(Lines[CursorLine], CursorCol)
    else if CursorLine > 0 then
    begin
      Dec(CursorLine);
      CursorCol := Length(Lines[CursorLine]);
      EnsureCursorVisible;
    end;
    Result := True;
    Exit;
  end;
  { v1.11.27: RIGHT -- next char or wrap (v1.11.28: SHIFT extends) }
  if Key = 'RIGHT' then
  begin
    if not ShiftHeld then
      MemoClearSelection(Self)
    else if not MemoHasSelection(Self) then
    begin
      SelAnchorLine := CursorLine;
      SelAnchorCol := CursorCol;
    end;
    if CursorCol < Length(Lines[CursorLine]) then
      CursorCol := Utf8NextChar(Lines[CursorLine], CursorCol)
    else if CursorLine < Lines.Count - 1 then
    begin
      Inc(CursorLine);
      CursorCol := 0;
      EnsureCursorVisible;
    end;
    Result := True;
    Exit;
  end;
  { v1.11.27: UP -- prev line (v1.11.28: SHIFT extends) }
  if Key = 'UP' then
  begin
    if not ShiftHeld then
      MemoClearSelection(Self)
    else if not MemoHasSelection(Self) then
    begin
      SelAnchorLine := CursorLine;
      SelAnchorCol := CursorCol;
    end;
    if CursorLine > 0 then
    begin
      Dec(CursorLine);
      if CursorCol > Length(Lines[CursorLine]) then
        CursorCol := Length(Lines[CursorLine]);
      EnsureCursorVisible;
    end;
    Result := True;
    Exit;
  end;
  { v1.11.27: DOWN -- next line (v1.11.28: SHIFT extends) }
  if Key = 'DOWN' then
  begin
    if not ShiftHeld then
      MemoClearSelection(Self)
    else if not MemoHasSelection(Self) then
    begin
      SelAnchorLine := CursorLine;
      SelAnchorCol := CursorCol;
    end;
    if CursorLine < Lines.Count - 1 then
    begin
      Inc(CursorLine);
      if CursorCol > Length(Lines[CursorLine]) then
        CursorCol := Length(Lines[CursorLine]);
      EnsureCursorVisible;
    end;
    Result := True;
    Exit;
  end;
  { v1.11.27: HOME (v1.11.28: SHIFT extends) }
  if Key = 'HOME' then
  begin
    if not ShiftHeld then
      MemoClearSelection(Self)
    else if not MemoHasSelection(Self) then
    begin
      SelAnchorLine := CursorLine;
      SelAnchorCol := CursorCol;
    end;
    CursorCol := 0;
    Result := True;
    Exit;
  end;
  { v1.11.27: END (v1.11.28: SHIFT extends) }
  if Key = 'END' then
  begin
    if not ShiftHeld then
      MemoClearSelection(Self)
    else if not MemoHasSelection(Self) then
    begin
      SelAnchorLine := CursorLine;
      SelAnchorCol := CursorCol;
    end;
    CursorCol := Length(Lines[CursorLine]);
    Result := True;
    Exit;
  end;
end;

{ v1.11.27: helper -- cursor col from click X in a single line string }
function GuiMemoCursorColFromX(St: TGuiSDLState;
  const LineStr: string; BaseX, MX: Integer): Integer;
var
  TargetX, PrefixW, PrefixH, BestDist, Dist, Pos: Integer;
begin
  Result := 0;
  if not Assigned(St) then Exit;
  if not Assigned(St.pTTF_SizeText) or not Assigned(St.Font) then Exit;
  TargetX := MX - BaseX;
  if TargetX <= 0 then Exit(0);
  BestDist := TargetX;
  Pos := 0;
  while Pos < Length(LineStr) do
  begin
    Pos := Utf8NextChar(LineStr, Pos);
    PrefixW := 0; PrefixH := 0;
    St.pTTF_SizeText(St.Font,
      PAnsiChar(AnsiString(Copy(LineStr, 1, Pos))),
      @PrefixW, @PrefixH);
    Dist := Abs(PrefixW - TargetX);
    if Dist < BestDist then
    begin
      BestDist := Dist;
      Result := Pos;
    end
    else
      Break;
  end;
end;

{ v1.11.31: rebuild VisualLines from Lines based on wrap settings }
procedure TGuiMemo.RebuildVisualLines;
var
  I, WAvail, ChunkStart, ChunkEnd, LastSpace, j: Integer;
  DigCount, CharW, PHtmp: Integer;
  LineStr, LinePart: string;
  TW, TH: Int32;
begin
  VisualLines.Clear;
  VisualToLogical.Clear;
  VisualStartCol.Clear;
  { v1.11.41: dynamic gutter width based on line count }
  if LineNumbersEnabled then
  begin
    DigCount := Length(IntToStr(Lines.Count));
    if DigCount < 2 then DigCount := 2;
    CharW := 0; PHtmp := 0;
    if Assigned(GGuiSDL) and Assigned(GGuiSDL.pTTF_SizeText)
       and Assigned(GGuiSDL.Font) then
      GGuiSDL.pTTF_SizeText(GGuiSDL.Font, PAnsiChar(AnsiString('0')), @CharW, @PHtmp);
    if CharW <= 0 then CharW := FontHeight div 2;
    if CharW <= 0 then CharW := 8;
    GutterWidth := DigCount * CharW + 14;
  end;
  { v1.11.32: subtract GutterWidth when line numbers ON }
  WAvail := W - PadLeft - ScrollBarWidth - 8;
  if LineNumbersEnabled then
    WAvail := WAvail - GutterWidth;
  if WAvail <= 0 then WAvail := 100;
  { if wrap disabled or font missing -- 1:1 mapping }
  if (not WrapEnabled) or (not Assigned(GGuiSDL))
     or (not Assigned(GGuiSDL.pTTF_SizeText)) or (not Assigned(GGuiSDL.Font)) then
  begin
    for I := 0 to Lines.Count - 1 do
    begin
      VisualLines.Add(Lines[I]);
      VisualToLogical.Add(Pointer(PtrInt(I)));
      VisualStartCol.Add(Pointer(PtrInt(0)));
    end;
    Exit;
  end;
  { wrap enabled: split each logical line at word boundaries }
  for I := 0 to Lines.Count - 1 do
  begin
    LineStr := Lines[I];
    if LineStr = '' then
    begin
      VisualLines.Add('');
      VisualToLogical.Add(Pointer(PtrInt(I)));
      VisualStartCol.Add(Pointer(PtrInt(0)));
      Continue;
    end;
    ChunkStart := 1;
    while ChunkStart <= Length(LineStr) do
    begin
      { find max chunk that fits }
      ChunkEnd := ChunkStart;
      while ChunkEnd <= Length(LineStr) do
      begin
        LinePart := Copy(LineStr, ChunkStart, ChunkEnd - ChunkStart + 1);
        TW := 0; TH := 0;
        GGuiSDL.pTTF_SizeText(GGuiSDL.Font,
          PAnsiChar(AnsiString(LinePart)), @TW, @TH);
        if TW > WAvail then Break;
        Inc(ChunkEnd);
      end;
      Dec(ChunkEnd);
      if ChunkEnd < ChunkStart then ChunkEnd := ChunkStart;
      { try break at last word boundary }
      LastSpace := 0;
      for j := ChunkStart to ChunkEnd do
        if LineStr[j] = ' ' then LastSpace := j;
      if (LastSpace > ChunkStart) and (ChunkEnd < Length(LineStr)) then
        ChunkEnd := LastSpace - 1;
      if ChunkEnd < ChunkStart then ChunkEnd := ChunkStart;
      LinePart := Copy(LineStr, ChunkStart, ChunkEnd - ChunkStart + 1);
      VisualLines.Add(LinePart);
      VisualToLogical.Add(Pointer(PtrInt(I)));
      VisualStartCol.Add(Pointer(PtrInt(ChunkStart - 1)));
      ChunkStart := ChunkEnd + 1;
      if (ChunkStart <= Length(LineStr)) and (LineStr[ChunkStart] = ' ') then
        Inc(ChunkStart);
    end;
  end;
end;

procedure TGuiMemo.Draw(GuiState: Pointer);
var
  St: TGuiSDLState;
  RectArr: array[0..3] of Int32;
  VC, I, LineIdx, DrawY, TextY: Integer;
  LineStr: string;
  PrefixW, PrefixH: Int32;
  SelS, SelE, SelSC, SelEC, StartCol, EndCol: Integer;
  PW1, PW2: Int32;
  PH1, PH2: Int32;
  ThumbH, ThumbY: Integer;
  TextX: Integer;
  LogIdx, PrevLogIdx: PtrInt;
  NumStr: string;
begin
  if not Visible then Exit;
  St := TGuiSDLState(GuiState);
  if not Assigned(St) then Exit;
  if not Assigned(St.Renderer) then Exit;
  { v1.11.30: measure FontHeight + recompute LineHeight once }
  if (FontHeight <= 0) and Assigned(St.pTTF_SizeText) and Assigned(St.Font) then
  begin
    PH1 := 0; PW1 := 0;
    St.pTTF_SizeText(St.Font, 'Ag', @PW1, @PH1);
    if PH1 > 0 then
    begin
      FontHeight := PH1;
      LineHeight := FontHeight + LineSpacing;
    end;
  end;
  { v1.11.31: rebuild visual lines cache (cheap if wrap disabled = 1:1) }
  RebuildVisualLines;
  { v1.11.32: text X offset (shifts for gutter) }
  TextX := X + PadLeft;
  if LineNumbersEnabled then
    TextX := TextX + GutterWidth;
  { v1.11.27: background }
  if Assigned(St.pSetRenderDrawColor) and Assigned(St.pRenderFillRect) then
  begin
    St.pSetRenderDrawColor(St.Renderer, BgR, BgG, BgB, 255);
    RectArr[0] := X; RectArr[1] := Y;
    RectArr[2] := W; RectArr[3] := H;
    St.pRenderFillRect(St.Renderer, @RectArr[0]);
  end;
  { v1.11.27: border }
  if Assigned(St.pRenderDrawRect) then
  begin
    St.pSetRenderDrawColor(St.Renderer, 100, 100, 100, 255);
    RectArr[0] := X; RectArr[1] := Y;
    RectArr[2] := W; RectArr[3] := H;
    St.pRenderDrawRect(St.Renderer, @RectArr[0]);
  end;
  { v1.11.32: line numbers gutter background (rendered after border, before selection) }
  if LineNumbersEnabled and Assigned(St.pSetRenderDrawColor)
     and Assigned(St.pRenderFillRect) then
  begin
    St.pSetRenderDrawColor(St.Renderer, 30, 30, 40, 255);
    RectArr[0] := X + 1; RectArr[1] := Y + 1;
    RectArr[2] := GutterWidth; RectArr[3] := H - 2;
    St.pRenderFillRect(St.Renderer, @RectArr[0]);
  end;
  { v1.11.28: compute VC once, before highlight and text render }
  VC := VisibleLineCount;
  { v1.11.28: selection highlight BEFORE text }
  if MemoHasSelection(Self) and Assigned(St.pTTF_SizeText)
     and Assigned(St.Font) and Assigned(St.pRenderFillRect) then
  begin
    MemoSelRange(Self, SelS, SelSC, SelE, SelEC);
    St.pSetRenderDrawColor(St.Renderer, 50, 100, 180, 255);
    for I := 0 to VC - 1 do
    begin
      LineIdx := ScrollTop + I;
      if (LineIdx < 0) or (LineIdx >= Lines.Count) then Continue;
      if (LineIdx < SelS) or (LineIdx > SelE) then Continue;
      LineStr := Lines[LineIdx];
      DrawY := Y + PadTop + I * LineHeight;
      StartCol := 0;
      EndCol := Length(LineStr);
      if LineIdx = SelS then StartCol := SelSC;
      if LineIdx = SelE then EndCol := SelEC;
      PW1 := 0; PH1 := 0;
      PW2 := 0; PH2 := 0;
      if StartCol > 0 then
        St.pTTF_SizeText(St.Font,
          PAnsiChar(AnsiString(Copy(LineStr, 1, StartCol))), @PW1, @PH1);
      if EndCol > 0 then
        St.pTTF_SizeText(St.Font,
          PAnsiChar(AnsiString(Copy(LineStr, 1, EndCol))), @PW2, @PH2);
      RectArr[0] := TextX + PW1;
      { v1.11.30: highlight height = FontHeight, aligned with text }
      if FontHeight > 0 then
        RectArr[1] := DrawY + (LineHeight - FontHeight) div 2
      else
        RectArr[1] := DrawY;
      RectArr[2] := PW2 - PW1;
      if FontHeight > 0 then
        RectArr[3] := FontHeight
      else
        RectArr[3] := LineHeight - 4;
      if RectArr[2] > 0 then
        St.pRenderFillRect(St.Renderer, @RectArr[0]);
    end;
  end;
  { v1.11.31: render visible visual lines (wrap-aware) }
  PrevLogIdx := -1;
  for I := 0 to VC - 1 do
  begin
    LineIdx := ScrollTop + I;
    if (LineIdx < 0) or (LineIdx >= VisualLines.Count) then Continue;
    LineStr := VisualLines[LineIdx];
    DrawY := Y + PadTop + I * LineHeight;
    { v1.11.30: vertical center text in LineHeight band }
    if FontHeight > 0 then
      TextY := DrawY + (LineHeight - FontHeight) div 2
    else
      TextY := DrawY;
    { v1.11.32: render line number (only for first visual line of each logical) }
    if LineNumbersEnabled and Assigned(St.pTTF_SizeText)
       and Assigned(St.Font) then
    begin
      LogIdx := PtrInt(VisualToLogical[LineIdx]);
      if LogIdx <> PrevLogIdx then
      begin
        NumStr := IntToStr(LogIdx + 1);
        { v1.11.41: right-align line number in gutter }
        PW1 := 0; PH1 := 0;
        St.pTTF_SizeText(St.Font, PAnsiChar(AnsiString(NumStr)), @PW1, @PH1);
        GuiDrawTextAt(St, X + GutterWidth - PW1 - 6, TextY, NumStr, 180, 180, 100);
        PrevLogIdx := LogIdx;
      end;
    end;
    if LineStr <> '' then
      GuiDrawTextAt(St, TextX, TextY, LineStr, FgR, FgG, FgB);
  end;
  { v1.11.27: cursor at current line + col (only when focused) }
  if Focused and Assigned(St.pRenderFillRect) and Assigned(St.pTTF_SizeText)
     and Assigned(St.Font) then
  begin
    LineStr := '';
    if (CursorLine >= 0) and (CursorLine < Lines.Count) then
      LineStr := Lines[CursorLine];
    PrefixW := 0; PrefixH := 0;
    if CursorCol > 0 then
      St.pTTF_SizeText(St.Font,
        PAnsiChar(AnsiString(Copy(LineStr, 1, CursorCol))),
        @PrefixW, @PrefixH);
    DrawY := Y + PadTop + (CursorLine - ScrollTop) * LineHeight;
    if (DrawY >= Y + PadTop) and (DrawY < Y + H - PadBottom) then
    begin
      St.pSetRenderDrawColor(St.Renderer, 255, 255, 255, 255);
      RectArr[0] := TextX + PrefixW;
      { v1.11.30: cursor height = FontHeight, aligned to text center }
      if FontHeight > 0 then
      begin
        RectArr[1] := DrawY + (LineHeight - FontHeight) div 2;
        RectArr[2] := 2;
        RectArr[3] := FontHeight;
      end
      else
      begin
        RectArr[1] := DrawY;
        RectArr[2] := 2;
        RectArr[3] := LineHeight - 4;
      end;
      St.pRenderFillRect(St.Renderer, @RectArr[0]);
    end;
  end;
  { v1.11.29: scrollbar (only if content overflows) }
  if (Lines.Count > VisibleLineCount) and Assigned(St.pRenderFillRect)
     and Assigned(St.pSetRenderDrawColor) then
  begin
    { background track }
    St.pSetRenderDrawColor(St.Renderer, 60, 60, 60, 255);
    RectArr[0] := X + W - ScrollBarWidth; RectArr[1] := Y;
    RectArr[2] := ScrollBarWidth; RectArr[3] := H;
    St.pRenderFillRect(St.Renderer, @RectArr[0]);
    { thumb (proportional) }
    ThumbH := (H * VisibleLineCount) div Lines.Count;
    if ThumbH < 20 then ThumbH := 20;
    if ThumbH > H then ThumbH := H;
    ThumbY := (H - ThumbH) * ScrollTop div (Lines.Count - VisibleLineCount);
    St.pSetRenderDrawColor(St.Renderer, 150, 150, 150, 255);
    RectArr[0] := X + W - ScrollBarWidth + 2; RectArr[1] := Y + ThumbY;
    RectArr[2] := ScrollBarWidth - 4; RectArr[3] := ThumbH;
    St.pRenderFillRect(St.Renderer, @RectArr[0]);
  end;
end;

function TGuiMemo.HandleMouse(MX, MY, Btn: Integer; Down: Boolean): Boolean;
var
  LineIdx, ColIdx, NewTop, TotalLines, DeltaY: Integer;
begin
  Result := False;
  if not Visible or not Enabled then Exit;
  { v1.11.29: scrollbar drag continues on mousemove (Btn=0) }
  if DraggingScroll then
  begin
    if not Down then
    begin
      DraggingScroll := False;
      Result := True;
      Exit;
    end;
    if Btn = 0 then
    begin
      DeltaY := MY - DragStartY;
      TotalLines := Lines.Count;
      if TotalLines > 0 then
      begin
        NewTop := DragStartTop + (DeltaY * TotalLines) div H;
        if NewTop < 0 then NewTop := 0;
        if NewTop > TotalLines - VisibleLineCount then
          NewTop := TotalLines - VisibleLineCount;
        if NewTop < 0 then NewTop := 0;
        ScrollTop := NewTop;
      end;
      Result := True;
      Exit;
    end;
  end;
  if Btn <> 1 then Exit;
  if (MX < X) or (MX >= X + W) or (MY < Y) or (MY >= Y + H) then Exit;
  { v1.11.29: scrollbar click area }
  if MX >= X + W - ScrollBarWidth then
  begin
    if Down then
    begin
      TotalLines := Lines.Count;
      if TotalLines > 0 then
      begin
        NewTop := ((MY - Y) * TotalLines) div H;
        if NewTop < 0 then NewTop := 0;
        if NewTop > TotalLines - VisibleLineCount then
          NewTop := TotalLines - VisibleLineCount;
        if NewTop < 0 then NewTop := 0;
        ScrollTop := NewTop;
        DragStartY := MY;
        DragStartTop := ScrollTop;
        DraggingScroll := True;
      end;
    end;
    Result := True;
    Exit;
  end;
  { regular text area click }
  if Down then
  begin
    if LineHeight <= 0 then LineHeight := 20;
    LineIdx := ScrollTop + (MY - Y - PadTop) div LineHeight;
    if LineIdx < 0 then LineIdx := 0;
    if LineIdx >= Lines.Count then LineIdx := Lines.Count - 1;
    CursorLine := LineIdx;
    if Assigned(GGuiSDL) then
    begin
      if LineNumbersEnabled then
        ColIdx := GuiMemoCursorColFromX(GGuiSDL, Lines[CursorLine], X + PadLeft + GutterWidth, MX)
      else
        ColIdx := GuiMemoCursorColFromX(GGuiSDL, Lines[CursorLine], X + PadLeft, MX);
    end
    else
      ColIdx := 0;
    CursorCol := ColIdx;
    EnsureCursorVisible;
    Result := True;
  end
  else
    Result := True;
end;

{ v1.11.33: ComboBox implementation }
constructor TGuiComboBox.Create(AID: Integer; AOwner: Pointer;
  AX, AY, AW: Integer; const AInitial: string;
  ABgR, ABgG, ABgB: UInt8);
begin
  inherited Create(AID, AOwner);
  X := AX; Y := AY; W := AW; H := 30;
  Items := TStringList.Create;
  Items.SkipLastLineBreak := True;
  SelectedIdx := -1;
  DropdownOpen := False;
  HoveredItemIdx := -1;
  BgR := ABgR; BgG := ABgG; BgB := ABgB;
  ItemHeight := 28;
  Focusable := True;
  if AInitial <> '' then
  begin
    Items.Add(AInitial);
    SelectedIdx := 0;
  end;
end;

destructor TGuiComboBox.Destroy;
begin
  if Assigned(Items) then Items.Free;
  inherited;
end;

function TGuiComboBox.SelectedText: string;
begin
  if (SelectedIdx >= 0) and (SelectedIdx < Items.Count) then
    Result := Items[SelectedIdx]
  else
    Result := '';
end;

procedure TGuiComboBox.ClosePopup;
begin
  DropdownOpen := False;
  HoveredItemIdx := -1;
end;

procedure TGuiComboBox.Draw(GuiState: Pointer);
var
  St: TGuiSDLState;
  RectArr: array[0..3] of Int32;
  Txt, ArrowTxt: string;
begin
  if not Visible then Exit;
  St := TGuiSDLState(GuiState);
  if not Assigned(St) then Exit;
  if not Assigned(St.Renderer) then Exit;
  { background }
  if Assigned(St.pSetRenderDrawColor) and Assigned(St.pRenderFillRect) then
  begin
    St.pSetRenderDrawColor(St.Renderer, BgR, BgG, BgB, 255);
    RectArr[0] := X; RectArr[1] := Y;
    RectArr[2] := W; RectArr[3] := H;
    St.pRenderFillRect(St.Renderer, @RectArr[0]);
  end;
  { border }
  if Assigned(St.pRenderDrawRect) then
  begin
    if Focused then
      St.pSetRenderDrawColor(St.Renderer, 255, 200, 50, 255)
    else
      St.pSetRenderDrawColor(St.Renderer, 100, 100, 100, 255);
    RectArr[0] := X; RectArr[1] := Y;
    RectArr[2] := W; RectArr[3] := H;
    St.pRenderDrawRect(St.Renderer, @RectArr[0]);
  end;
  { selected text }
  Txt := SelectedText;
  if Txt <> '' then
    GuiDrawTextAt(St, X + 6, Y + (H - 16) div 2, Txt, FgR, FgG, FgB);
  { arrow (down) -- simple "v" char }
  ArrowTxt := 'v';
  GuiDrawTextAt(St, X + W - 18, Y + (H - 16) div 2, ArrowTxt, 200, 200, 200);
end;

procedure TGuiComboBox.DrawPopup(GuiState: Pointer);
var
  St: TGuiSDLState;
  RectArr: array[0..3] of Int32;
  PopY, PopH, I, ItemY: Integer;
  ItemStr: string;
  CR, CG, CB: UInt8;
begin
  if not Visible or not DropdownOpen then Exit;
  if Items.Count = 0 then Exit;
  St := TGuiSDLState(GuiState);
  if not Assigned(St) then Exit;
  if not Assigned(St.Renderer) then Exit;
  PopY := Y + H;
  PopH := Items.Count * ItemHeight;
  { popup background }
  if Assigned(St.pSetRenderDrawColor) and Assigned(St.pRenderFillRect) then
  begin
    St.pSetRenderDrawColor(St.Renderer, 45, 45, 60, 255);
    RectArr[0] := X; RectArr[1] := PopY;
    RectArr[2] := W; RectArr[3] := PopH;
    St.pRenderFillRect(St.Renderer, @RectArr[0]);
  end;
  { popup border }
  if Assigned(St.pRenderDrawRect) then
  begin
    St.pSetRenderDrawColor(St.Renderer, 150, 150, 150, 255);
    RectArr[0] := X; RectArr[1] := PopY;
    RectArr[2] := W; RectArr[3] := PopH;
    St.pRenderDrawRect(St.Renderer, @RectArr[0]);
  end;
  { items }
  for I := 0 to Items.Count - 1 do
  begin
    ItemY := PopY + I * ItemHeight;
    { hover highlight }
    if I = HoveredItemIdx then
    begin
      if Assigned(St.pSetRenderDrawColor) and Assigned(St.pRenderFillRect) then
      begin
        St.pSetRenderDrawColor(St.Renderer, 70, 110, 180, 255);
        RectArr[0] := X + 1; RectArr[1] := ItemY + 1;
        RectArr[2] := W - 2; RectArr[3] := ItemHeight - 2;
        St.pRenderFillRect(St.Renderer, @RectArr[0]);
      end;
    end;
    { selected mark (arrow prefix) }
    ItemStr := Items[I];
    if I = SelectedIdx then
    begin
      CR := 255; CG := 255; CB := 100;
      ItemStr := '> ' + ItemStr;
    end
    else
    begin
      CR := 220; CG := 220; CB := 220;
    end;
    GuiDrawTextAt(St, X + 6, ItemY + (ItemHeight - 16) div 2,
      ItemStr, CR, CG, CB);
  end;
end;

function TGuiComboBox.HandleMouse(MX, MY, Btn: Integer; Down: Boolean): Boolean;
var
  PopY, ItemIdx: Integer;
begin
  Result := False;
  if not Visible or not Enabled then Exit;
  { v1.11.33: mousemove (Btn=0 from dispatch drag path) -- update hover }
  if Btn = 0 then
  begin
    if DropdownOpen then
    begin
      if PopupContains(MX, MY) then
      begin
        PopY := Y + H;
        ItemIdx := (MY - PopY) div ItemHeight;
        if (ItemIdx >= 0) and (ItemIdx < Items.Count) then
          HoveredItemIdx := ItemIdx
        else
          HoveredItemIdx := -1;
      end
      else
        HoveredItemIdx := -1;
    end;
    Exit;
  end;
  if Btn <> 1 then Exit;
  { v1.11.33: mousedown inside combo box -- toggle dropdown }
  if (MX >= X) and (MX < X + W) and (MY >= Y) and (MY < Y + H) then
  begin
    if Down then
    begin
      if DropdownOpen then
        ClosePopup
      else if Items.Count > 0 then
      begin
        DropdownOpen := True;
        HoveredItemIdx := SelectedIdx;
      end;
      Result := True;
    end
    else
      Result := True;
    Exit;
  end;
  { v1.11.33: mousedown inside popup -- select item }
  if Down and PopupContains(MX, MY) then
  begin
    PopY := Y + H;
    ItemIdx := (MY - PopY) div ItemHeight;
    if (ItemIdx >= 0) and (ItemIdx < Items.Count) then
    begin
      SelectedIdx := ItemIdx;
      ClosePopup;
    end;
    Result := True;
    Exit;
  end;
  { v1.11.33: mousedown elsewhere while open -- close popup, don't consume }
  if Down and DropdownOpen then
  begin
    ClosePopup;
    Result := False;
    Exit;
  end;
end;

function TGuiComboBox.HandleKey(const Key: string; Down: Boolean): Boolean;
begin
  Result := False;
  if not Visible or not Enabled then Exit;
  if not Down then Exit;
  { v1.11.33: ENTER -- open/select }
  if Key = 'ENTER' then
  begin
    if DropdownOpen then
    begin
      if (HoveredItemIdx >= 0) and (HoveredItemIdx < Items.Count) then
        SelectedIdx := HoveredItemIdx;
      ClosePopup;
    end
    else if Items.Count > 0 then
    begin
      DropdownOpen := True;
      HoveredItemIdx := SelectedIdx;
    end;
    Result := True;
    Exit;
  end;
  { v1.11.33: SPACE -- toggle }
  if Key = 'SPACE' then
  begin
    if DropdownOpen then
      ClosePopup
    else if Items.Count > 0 then
    begin
      DropdownOpen := True;
      HoveredItemIdx := SelectedIdx;
    end;
    Result := True;
    Exit;
  end;
  { v1.11.33: ESC -- close }
  if Key = 'ESC' then
  begin
    if DropdownOpen then
    begin
      ClosePopup;
      Result := True;
    end;
    Exit;
  end;
  { v1.11.33: UP -- prev item }
  if Key = 'UP' then
  begin
    if DropdownOpen then
    begin
      if HoveredItemIdx > 0 then
        Dec(HoveredItemIdx)
      else if (HoveredItemIdx < 0) and (Items.Count > 0) then
        HoveredItemIdx := Items.Count - 1;
      Result := True;
    end
    else if SelectedIdx > 0 then
    begin
      Dec(SelectedIdx);
      Result := True;
    end;
    Exit;
  end;
  { v1.11.33: DOWN -- next item }
  if Key = 'DOWN' then
  begin
    if DropdownOpen then
    begin
      if HoveredItemIdx < Items.Count - 1 then
        Inc(HoveredItemIdx)
      else
        HoveredItemIdx := 0;
      Result := True;
    end
    else if SelectedIdx < Items.Count - 1 then
    begin
      Inc(SelectedIdx);
      Result := True;
    end;
    Exit;
  end;
end;

function TGuiComboBox.PopupContains(MX, MY: Integer): Boolean;
var
  PopY, PopH: Integer;
begin
  Result := False;
  if not DropdownOpen or (Items.Count = 0) then Exit;
  PopY := Y + H;
  PopH := Items.Count * ItemHeight;
  Result := (MX >= X) and (MX < X + W) and
            (MY >= PopY) and (MY < PopY + PopH);
end;

{ v1.11.34: ListBox widget implementation }
constructor TGuiListBox.Create(AID: Integer; AOwner: Pointer;
  AX, AY, AW, AH: Integer; const AInitial: string;
  ABgR, ABgG, ABgB: UInt8);
begin
  inherited Create(AID, AOwner);
  X := AX; Y := AY; W := AW; H := AH;
  Items := TStringList.Create;
  Items.SkipLastLineBreak := True;
  SelectedIdx := -1;
  ScrollTop := 0;
  HoveredItemIdx := -1;
  BgR := ABgR; BgG := ABgG; BgB := ABgB;
  ItemHeight := 28;
  ScrollBarWidth := 12;
  DraggingScroll := False;
  DragStartY := 0;
  DragStartTop := 0;
  Focusable := True;
  if AInitial <> '' then
  begin
    Items.Add(AInitial);
    SelectedIdx := 0;
  end;
end;

destructor TGuiListBox.Destroy;
begin
  if Assigned(Items) then Items.Free;
  inherited;
end;

function TGuiListBox.SelectedText: string;
begin
  if (SelectedIdx >= 0) and (SelectedIdx < Items.Count) then
    Result := Items[SelectedIdx]
  else
    Result := '';
end;

function TGuiListBox.VisibleItemCount: Integer;
begin
  Result := (H - 8) div ItemHeight;
  if Result < 1 then Result := 1;
end;

procedure TGuiListBox.EnsureSelectedVisible;
var
  VC: Integer;
begin
  if SelectedIdx < 0 then Exit;
  VC := VisibleItemCount;
  if SelectedIdx < ScrollTop then
    ScrollTop := SelectedIdx
  else if SelectedIdx >= ScrollTop + VC then
    ScrollTop := SelectedIdx - VC + 1;
  if ScrollTop < 0 then ScrollTop := 0;
  if ScrollTop > Items.Count - VC then
    ScrollTop := Items.Count - VC;
  if ScrollTop < 0 then ScrollTop := 0;
end;

procedure TGuiListBox.Draw(GuiState: Pointer);
var
  St: TGuiSDLState;
  RectArr: array[0..3] of Int32;
  VC, I, ItemIdx, ItemY, ThumbH, ThumbY: Integer;
  ItemStr: string;
  CR, CG, CB: UInt8;
begin
  if not Visible then Exit;
  St := TGuiSDLState(GuiState);
  if not Assigned(St) then Exit;
  if not Assigned(St.Renderer) then Exit;
  { background }
  if Assigned(St.pSetRenderDrawColor) and Assigned(St.pRenderFillRect) then
  begin
    St.pSetRenderDrawColor(St.Renderer, BgR, BgG, BgB, 255);
    RectArr[0] := X; RectArr[1] := Y;
    RectArr[2] := W; RectArr[3] := H;
    St.pRenderFillRect(St.Renderer, @RectArr[0]);
  end;
  { border (yellow when focused) }
  if Assigned(St.pRenderDrawRect) then
  begin
    if Focused then
      St.pSetRenderDrawColor(St.Renderer, 255, 200, 50, 255)
    else
      St.pSetRenderDrawColor(St.Renderer, 100, 100, 100, 255);
    RectArr[0] := X; RectArr[1] := Y;
    RectArr[2] := W; RectArr[3] := H;
    St.pRenderDrawRect(St.Renderer, @RectArr[0]);
  end;
  { items }
  VC := VisibleItemCount;
  for I := 0 to VC - 1 do
  begin
    ItemIdx := ScrollTop + I;
    if (ItemIdx < 0) or (ItemIdx >= Items.Count) then Continue;
    ItemY := Y + 4 + I * ItemHeight;
    { selected highlight }
    if ItemIdx = SelectedIdx then
    begin
      if Assigned(St.pSetRenderDrawColor) and Assigned(St.pRenderFillRect) then
      begin
        St.pSetRenderDrawColor(St.Renderer, 70, 110, 180, 255);
        RectArr[0] := X + 1; RectArr[1] := ItemY;
        RectArr[2] := W - ScrollBarWidth - 2; RectArr[3] := ItemHeight;
        St.pRenderFillRect(St.Renderer, @RectArr[0]);
      end;
      CR := 255; CG := 255; CB := 100;
    end
    { hover highlight }
    else if ItemIdx = HoveredItemIdx then
    begin
      if Assigned(St.pSetRenderDrawColor) and Assigned(St.pRenderFillRect) then
      begin
        St.pSetRenderDrawColor(St.Renderer, 60, 60, 90, 255);
        RectArr[0] := X + 1; RectArr[1] := ItemY;
        RectArr[2] := W - ScrollBarWidth - 2; RectArr[3] := ItemHeight;
        St.pRenderFillRect(St.Renderer, @RectArr[0]);
      end;
      CR := 230; CG := 230; CB := 230;
    end
    else
    begin
      CR := 220; CG := 220; CB := 220;
    end;
    ItemStr := Items[ItemIdx];
    GuiDrawTextAt(St, X + 8, ItemY + (ItemHeight - 16) div 2,
      ItemStr, CR, CG, CB);
  end;
  { scrollbar (only if overflow) }
  if (Items.Count > VC) and Assigned(St.pRenderFillRect)
     and Assigned(St.pSetRenderDrawColor) then
  begin
    St.pSetRenderDrawColor(St.Renderer, 60, 60, 60, 255);
    RectArr[0] := X + W - ScrollBarWidth; RectArr[1] := Y;
    RectArr[2] := ScrollBarWidth; RectArr[3] := H;
    St.pRenderFillRect(St.Renderer, @RectArr[0]);
    ThumbH := (H * VC) div Items.Count;
    if ThumbH < 20 then ThumbH := 20;
    if ThumbH > H then ThumbH := H;
    if Items.Count > VC then
      ThumbY := (H - ThumbH) * ScrollTop div (Items.Count - VC)
    else
      ThumbY := 0;
    St.pSetRenderDrawColor(St.Renderer, 150, 150, 150, 255);
    RectArr[0] := X + W - ScrollBarWidth + 2; RectArr[1] := Y + ThumbY;
    RectArr[2] := ScrollBarWidth - 4; RectArr[3] := ThumbH;
    St.pRenderFillRect(St.Renderer, @RectArr[0]);
  end;
end;
//batas
function TGuiListBox.HandleMouse(MX, MY, Btn: Integer; Down: Boolean): Boolean;
var
  VC, ItemIdx, NewTop, DeltaY: Integer;
begin
  Result := False;
  if not Visible or not Enabled then Exit;
  { scrollbar drag continues on mousemove (Btn=0) }
  if DraggingScroll then
  begin
    if not Down then
    begin
      DraggingScroll := False;
      Result := True;
      Exit;
    end;
    if Btn = 0 then
    begin
      DeltaY := MY - DragStartY;
      VC := VisibleItemCount;
      if Items.Count > VC then
      begin
        NewTop := DragStartTop + (DeltaY * Items.Count) div H;
        if NewTop < 0 then NewTop := 0;
        if NewTop > Items.Count - VC then NewTop := Items.Count - VC;
        if NewTop < 0 then NewTop := 0;
        ScrollTop := NewTop;
      end;
      Result := True;
      Exit;
    end;
  end;
  { mousemove (no button) -- update hover }
  if Btn = 0 then
  begin
    VC := VisibleItemCount;
    if (MX >= X) and (MX < X + W - ScrollBarWidth) and
       (MY >= Y + 4) and (MY < Y + 4 + VC * ItemHeight) then
    begin
      ItemIdx := ScrollTop + (MY - Y - 4) div ItemHeight;
      if (ItemIdx >= 0) and (ItemIdx < Items.Count) then
        HoveredItemIdx := ItemIdx
      else
        HoveredItemIdx := -1;
    end
    else
      HoveredItemIdx := -1;
    Exit;
  end;
  if Btn <> 1 then Exit;
  if (MX < X) or (MX >= X + W) or (MY < Y) or (MY >= Y + H) then Exit;
  { scrollbar area }
  if MX >= X + W - ScrollBarWidth then
  begin
    if Down then
    begin
      VC := VisibleItemCount;
      if Items.Count > VC then
      begin
        NewTop := ((MY - Y) * Items.Count) div H;
        if NewTop < 0 then NewTop := 0;
        if NewTop > Items.Count - VC then NewTop := Items.Count - VC;
        if NewTop < 0 then NewTop := 0;
        ScrollTop := NewTop;
        DragStartY := MY;
        DragStartTop := ScrollTop;
        DraggingScroll := True;
      end;
    end;
    Result := True;
    Exit;
  end;
  { item click (mousedown) }
  if Down then
  begin
    VC := VisibleItemCount;
    ItemIdx := ScrollTop + (MY - Y - 4) div ItemHeight;
    if (ItemIdx >= 0) and (ItemIdx < Items.Count) and
       (MY >= Y + 4) and (MY < Y + 4 + VC * ItemHeight) then
    begin
      SelectedIdx := ItemIdx;
      HoveredItemIdx := ItemIdx;
    end;
    Result := True;
    Exit;
  end
  else
    Result := True;
end;

function TGuiListBox.HandleKey(const Key: string; Down: Boolean): Boolean;
var
  VC: Integer;
begin
  Result := False;
  if not Visible or not Enabled then Exit;
  if not Down then Exit;
  if Items.Count = 0 then Exit;
  VC := VisibleItemCount;
  { ENTER/SPACE -- activate selected (already selected) }
  if (Key = 'ENTER') or (Key = 'SPACE') then
  begin
    if SelectedIdx < 0 then
      SelectedIdx := 0;
    Result := True;
    Exit;
  end;
  { UP -- prev item }
  if Key = 'UP' then
  begin
    if SelectedIdx > 0 then
      Dec(SelectedIdx)
    else if SelectedIdx < 0 then
      SelectedIdx := 0;
    EnsureSelectedVisible;
    Result := True;
    Exit;
  end;
  { DOWN -- next item }
  if Key = 'DOWN' then
  begin
    if SelectedIdx < Items.Count - 1 then
      Inc(SelectedIdx)
    else if SelectedIdx < 0 then
      SelectedIdx := 0;
    EnsureSelectedVisible;
    Result := True;
    Exit;
  end;
  { PAGEUP -- jump VC up }
  if Key = 'PAGEUP' then
  begin
    if SelectedIdx < 0 then SelectedIdx := 0;
    Dec(SelectedIdx, VC);
    if SelectedIdx < 0 then SelectedIdx := 0;
    EnsureSelectedVisible;
    Result := True;
    Exit;
  end;
  { PAGEDOWN -- jump VC down }
  if Key = 'PAGEDOWN' then
  begin
    if SelectedIdx < 0 then SelectedIdx := 0;
    Inc(SelectedIdx, VC);
    if SelectedIdx >= Items.Count then SelectedIdx := Items.Count - 1;
    EnsureSelectedVisible;
    Result := True;
    Exit;
  end;
  { HOME -- first item }
  if Key = 'HOME' then
  begin
    SelectedIdx := 0;
    EnsureSelectedVisible;
    Result := True;
    Exit;
  end;
  { END -- last item }
  if Key = 'END' then
  begin
    SelectedIdx := Items.Count - 1;
    EnsureSelectedVisible;
    Result := True;
    Exit;
  end;
end;

{ v1.11.35: Checkbox widget implementation }
constructor TGuiCheckbox.Create(AID: Integer; AOwner: Pointer;
  AX, AY: Integer; const ACaption: string; AChecked: Boolean;
  ABgR, ABgG, ABgB: UInt8);
begin
  inherited Create(AID, AOwner);
  X := AX; Y := AY;
  Caption := ACaption;
  BoxSize := 24;
  W := BoxSize + 8 + Length(ACaption) * 10;
  if W < 100 then W := 100;
  H := BoxSize + 6;
  Checked := AChecked;
  BgR := ABgR; BgG := ABgG; BgB := ABgB;
  Focusable := True;
end;

procedure TGuiCheckbox.Draw(GuiState: Pointer);
var
  St: TGuiSDLState;
  RectArr: array[0..3] of Int32;
begin
  if not Visible then Exit;
  St := TGuiSDLState(GuiState);
  if not Assigned(St) then Exit;
  if not Assigned(St.Renderer) then Exit;
  { box background }
  if Assigned(St.pSetRenderDrawColor) and Assigned(St.pRenderFillRect) then
  begin
    St.pSetRenderDrawColor(St.Renderer, BgR, BgG, BgB, 255);
    RectArr[0] := X; RectArr[1] := Y;
    RectArr[2] := BoxSize; RectArr[3] := BoxSize;
    St.pRenderFillRect(St.Renderer, @RectArr[0]);
  end;
  { box border (focused = yellow) }
  if Assigned(St.pRenderDrawRect) then
  begin
    if Focused then
      St.pSetRenderDrawColor(St.Renderer, 255, 200, 50, 255)
    else
      St.pSetRenderDrawColor(St.Renderer, 150, 150, 150, 255);
    RectArr[0] := X; RectArr[1] := Y;
    RectArr[2] := BoxSize; RectArr[3] := BoxSize;
    St.pRenderDrawRect(St.Renderer, @RectArr[0]);
  end;
  { checkmark if checked }
  if Checked and Assigned(St.pRenderFillRect) then
  begin
    St.pSetRenderDrawColor(St.Renderer, 100, 220, 100, 255);
    RectArr[0] := X + 6; RectArr[1] := Y + 6;
    RectArr[2] := BoxSize - 12; RectArr[3] := BoxSize - 12;
    St.pRenderFillRect(St.Renderer, @RectArr[0]);
  end;
  { caption right of box }
  if Caption <> '' then
    GuiDrawTextAt(St, X + BoxSize + 8, Y + (BoxSize - 16) div 2,
      Caption, FgR, FgG, FgB);
end;

function TGuiCheckbox.HandleMouse(MX, MY, Btn: Integer; Down: Boolean): Boolean;
begin
  Result := False;
  if not Visible or not Enabled then Exit;
  if Btn <> 1 then Exit;
  if not Down then
  begin
    Result := True;
    Exit;
  end;
  if (MX < X) or (MX >= X + W) or (MY < Y) or (MY >= Y + H) then Exit;
  Checked := not Checked;
  Result := True;
end;

function TGuiCheckbox.HandleKey(const Key: string; Down: Boolean): Boolean;
begin
  Result := False;
  if not Visible or not Enabled then Exit;
  if not Down then Exit;
  if (Key = 'SPACE') or (Key = 'ENTER') then
  begin
    Checked := not Checked;
    Result := True;
  end;
end;

{ v1.11.35: Radio widget implementation }
constructor TGuiRadio.Create(AID: Integer; AOwner: Pointer;
  AX, AY: Integer; const ACaption: string; AGroupId: Integer;
  AChecked: Boolean; ABgR, ABgG, ABgB: UInt8);
begin
  inherited Create(AID, AOwner);
  X := AX; Y := AY;
  Caption := ACaption;
  GroupId := AGroupId;
  BoxSize := 24;
  W := BoxSize + 8 + Length(ACaption) * 10;
  if W < 100 then W := 100;
  H := BoxSize + 6;
  Checked := AChecked;
  BgR := ABgR; BgG := ABgG; BgB := ABgB;
  Focusable := True;
end;

procedure TGuiRadio.SelectSelf;
var
  I: Integer;
  Win: TGuiSDLWindow;
  Other: TGuiRadio;
begin
  if not Assigned(OwnerWindow) then Exit;
  Win := TGuiSDLWindow(OwnerWindow);
  if not Assigned(Win.Widgets) then Exit;
  for I := 0 to Win.Widgets.Count - 1 do
  begin
    if not (TGuiWidget(Win.Widgets[I]) is TGuiRadio) then Continue;
    Other := TGuiRadio(Win.Widgets[I]);
    if (Other.ID <> ID) and (Other.GroupId = GroupId) then
      Other.Checked := False;
  end;
  Checked := True;
end;

procedure TGuiRadio.Draw(GuiState: Pointer);
var
  St: TGuiSDLState;
  RectArr: array[0..3] of Int32;
  R: Integer;
begin
  if not Visible then Exit;
  St := TGuiSDLState(GuiState);
  if not Assigned(St) then Exit;
  if not Assigned(St.Renderer) then Exit;
  { background circle }
  if Assigned(St.pSetRenderDrawColor) and Assigned(St.pRenderFillRect) then
  begin
    St.pSetRenderDrawColor(St.Renderer, BgR, BgG, BgB, 255);
    RectArr[0] := X; RectArr[1] := Y;
    RectArr[2] := BoxSize; RectArr[3] := BoxSize;
    St.pRenderFillRect(St.Renderer, @RectArr[0]);
  end;
  { border (focused = yellow) }
  if Assigned(St.pRenderDrawRect) then
  begin
    if Focused then
      St.pSetRenderDrawColor(St.Renderer, 255, 200, 50, 255)
    else
      St.pSetRenderDrawColor(St.Renderer, 150, 150, 150, 255);
    RectArr[0] := X; RectArr[1] := Y;
    RectArr[2] := BoxSize; RectArr[3] := BoxSize;
    St.pRenderDrawRect(St.Renderer, @RectArr[0]);
  end;
  { inner dot if checked }
  if Checked and Assigned(St.pRenderFillRect) then
  begin
    St.pSetRenderDrawColor(St.Renderer, 100, 220, 100, 255);
    R := BoxSize div 3;
    RectArr[0] := X + (BoxSize - R) div 2; RectArr[1] := Y + (BoxSize - R) div 2;
    RectArr[2] := R; RectArr[3] := R;
    St.pRenderFillRect(St.Renderer, @RectArr[0]);
  end;
  { caption }
  if Caption <> '' then
    GuiDrawTextAt(St, X + BoxSize + 8, Y + (BoxSize - 16) div 2,
      Caption, FgR, FgG, FgB);
end;

function TGuiRadio.HandleMouse(MX, MY, Btn: Integer; Down: Boolean): Boolean;
begin
  Result := False;
  if not Visible or not Enabled then Exit;
  if Btn <> 1 then Exit;
  if not Down then
  begin
    Result := True;
    Exit;
  end;
  if (MX < X) or (MX >= X + W) or (MY < Y) or (MY >= Y + H) then Exit;
  SelectSelf;
  Result := True;
end;

function TGuiRadio.HandleKey(const Key: string; Down: Boolean): Boolean;
begin
  Result := False;
  if not Visible or not Enabled then Exit;
  if not Down then Exit;
  if (Key = 'SPACE') or (Key = 'ENTER') then
  begin
    SelectSelf;
    Result := True;
  end;
end;

constructor TGuiSDLState.Create;
begin
  inherited;
  LibHandle := NilHandle;
  Window := nil;
  Renderer := nil;
  EventBuf := nil;
  IsInit := False;
  IsClosed := False;
  LastError := '';
  TTFHandle := NilHandle;
  Font := nil;
  FontSize := 0;
  FontPath := '';
  IsTTFInit := False;
  ImageHandle := NilHandle;
  Textures := TGuiTextureMap.Create;
  NextTexID := 1;
  MixerHandle := NilHandle;
  IsMixerInit := False;
  CurrentMusic := nil;
  SoundMap := TGuiSoundMap.Create;
  NextSoundID := 1;
  Windows := TGuiWindowMap.Create;
  NextWindowID := 1;
  FocusedWindowID := 0;
  LastMouseX := 0;
  LastMouseY := 0;
  MouseButtonState := 0;
  ModState := 0;
  PressedKeys := TStringList.Create;
  PressedKeys.Sorted := True;
  PressedKeys.Duplicates := dupIgnore;
  TextInputActive := False;
  NextWidgetID := 1;
end;

destructor TGuiSDLState.Destroy;
begin
  EnsureCleanup;
  if Assigned(PressedKeys) then
  begin
    PressedKeys.Free;
    PressedKeys := nil;
  end;
  inherited;
end;

procedure TGuiSDLState.EnsureCleanup;
var
  I: Integer;
begin
  { Audio cleanup first }
  if Assigned(pMix_HaltMusic) then try pMix_HaltMusic(); except end;
  if Assigned(CurrentMusic) and Assigned(pMix_FreeMusic) then
  begin
    try pMix_FreeMusic(CurrentMusic); except end;
    CurrentMusic := nil;
  end;
  if Assigned(SoundMap) then
  begin
    for I := 0 to SoundMap.Count - 1 do
    begin
      if Assigned(SoundMap.Data[I]) and Assigned(pMix_FreeChunk) then
        try pMix_FreeChunk(SoundMap.Data[I]); except end;
    end;
    try SoundMap.Free; except end;
    SoundMap := nil;
  end;
  if IsMixerInit and Assigned(pMix_CloseAudio) then
  begin
    try pMix_CloseAudio(); except end;
    IsMixerInit := False;
  end;
  { Window map cleanup }
  if Assigned(Windows) then
  begin
    for I := 0 to Windows.Count - 1 do
    begin
      if Assigned(Windows.Data[I]) then
      begin
        if Assigned(Windows.Data[I].Renderer) and Assigned(pDestroyRenderer) then
          try pDestroyRenderer(Windows.Data[I].Renderer); except end;
        if Assigned(Windows.Data[I].Window) and Assigned(pDestroyWindow) then
          try pDestroyWindow(Windows.Data[I].Window); except end;
        try Windows.Data[I].Free; except end;
      end;
    end;
    try Windows.Free; except end;
    Windows := nil;
  end;
  Window := nil;
  Renderer := nil;
  EventBuf := nil;
  { Texture cleanup }
  if Assigned(Textures) then
  begin
    for I := 0 to Textures.Count - 1 do
    begin
      if Assigned(Textures.Data[I]) then
      begin
        if Assigned(Textures.Data[I].Tex) and Assigned(pDestroyTexture) then
          try pDestroyTexture(Textures.Data[I].Tex); except end;
        try Textures.Data[I].Free; except end;
      end;
    end;
    try Textures.Free; except end;
    Textures := nil;
  end;
  if Assigned(Font) and Assigned(pTTF_CloseFont) then
  begin
    try pTTF_CloseFont(Font); except end;
    Font := nil;
  end;
  if IsTTFInit and Assigned(pTTF_Quit) then
  begin
    try pTTF_Quit(); except end;
    IsTTFInit := False;
  end;
  if Assigned(Renderer) and Assigned(pDestroyRenderer) then
  begin
    try pDestroyRenderer(Renderer); except end;
    Renderer := nil;
  end;
  if Assigned(Window) and Assigned(pDestroyWindow) then
  begin
    try pDestroyWindow(Window); except end;
    Window := nil;
  end;
  if IsInit and Assigned(pQuit) then
  begin
    try pQuit(); except end;
    IsInit := False;
  end;
  if Assigned(EventBuf) then
  begin
    FreeMem(EventBuf);
    EventBuf := nil;
  end;
end;

//native GUI
function GuiSDLLoadLib(State: TGuiSDLState): Boolean;
const
  CANDIDATES: array[0..4] of string = (
    '/data/data/com.termux/files/usr/lib/libSDL2-2.0.so',
    '/data/data/com.termux/files/usr/lib/libSDL2.so',
    'libSDL2-2.0.so',
    'libSDL2.so',
    'libSDL2-2.0.so.0'
  );
var
  I: Integer;
begin
  Result := False;
  if State.LibHandle <> NilHandle then Exit(True);
  for I := 0 to High(CANDIDATES) do
  begin
    State.LibHandle := LoadLibrary(CANDIDATES[I]);
    if State.LibHandle <> NilHandle then Break;
  end;
  if State.LibHandle = NilHandle then Exit;
  Pointer(State.pInit)               := GetProcAddress(State.LibHandle, 'SDL_Init');
  Pointer(State.pQuit)               := GetProcAddress(State.LibHandle, 'SDL_Quit');
  Pointer(State.pCreateWindow)       := GetProcAddress(State.LibHandle, 'SDL_CreateWindow');
  Pointer(State.pDestroyWindow)      := GetProcAddress(State.LibHandle, 'SDL_DestroyWindow');
  Pointer(State.pGetError)           := GetProcAddress(State.LibHandle, 'SDL_GetError');
  Pointer(State.pPollEvent)          := GetProcAddress(State.LibHandle, 'SDL_PollEvent');
  { v1.11.14: text input }
  Pointer(State.pStartTextInput)     := GetProcAddress(State.LibHandle, 'SDL_StartTextInput');
  Pointer(State.pStopTextInput)      := GetProcAddress(State.LibHandle, 'SDL_StopTextInput');
  { v1.11.26: clipboard }
  Pointer(State.pGetClipboardText)   := GetProcAddress(State.LibHandle, 'SDL_GetClipboardText');
  Pointer(State.pSetClipboardText)   := GetProcAddress(State.LibHandle, 'SDL_SetClipboardText');
  Pointer(State.pSDLFree)            := GetProcAddress(State.LibHandle, 'SDL_free');
  Pointer(State.pSetWindowTitle)     := GetProcAddress(State.LibHandle, 'SDL_SetWindowTitle');
  Pointer(State.pGetTicks)           := GetProcAddress(State.LibHandle, 'SDL_GetTicks');
  Pointer(State.pDelay)              := GetProcAddress(State.LibHandle, 'SDL_Delay');
  Pointer(State.pCreateRenderer)     := GetProcAddress(State.LibHandle, 'SDL_CreateRenderer');
  Pointer(State.pDestroyRenderer)    := GetProcAddress(State.LibHandle, 'SDL_DestroyRenderer');
  Pointer(State.pSetRenderDrawColor) := GetProcAddress(State.LibHandle, 'SDL_SetRenderDrawColor');
  Pointer(State.pRenderClear)        := GetProcAddress(State.LibHandle, 'SDL_RenderClear');
  Pointer(State.pRenderPresent)      := GetProcAddress(State.LibHandle, 'SDL_RenderPresent');
  Pointer(State.pRenderDrawPoint)    := GetProcAddress(State.LibHandle, 'SDL_RenderDrawPoint');
  Pointer(State.pRenderDrawLine)     := GetProcAddress(State.LibHandle, 'SDL_RenderDrawLine');
  Pointer(State.pRenderDrawRect)     := GetProcAddress(State.LibHandle, 'SDL_RenderDrawRect');
  Pointer(State.pRenderFillRect)     := GetProcAddress(State.LibHandle, 'SDL_RenderFillRect');
  { v1.12.6: clip rect for scroll container }
  Pointer(State.pRenderSetClipRect)  := GetProcAddress(State.LibHandle, 'SDL_RenderSetClipRect');
  Pointer(State.pGetMouseState)      := GetProcAddress(State.LibHandle, 'SDL_GetMouseState');
  // v1.10.0: Hi-DPI support (SDL 2.0.4+)
  Pointer(State.pGetDisplayDPI) := GetProcAddress(State.LibHandle, 'SDL_GetDisplayDPI');
  State.FDPIScale := 1.0;
  State.FAutoScale := False;
  if not (Assigned(State.pInit) and Assigned(State.pQuit) and
          Assigned(State.pCreateWindow) and Assigned(State.pPollEvent)) then
  begin
    UnloadLibrary(State.LibHandle);
    State.LibHandle := NilHandle;
    Exit(False);
  end;
  Result := True;
end;

function GuiSDLEnsureTTF: Boolean;
const
  TTF_CANDIDATES: array[0..3] of string = (
    '/data/data/com.termux/files/usr/lib/libSDL2_ttf.so',
    '/data/data/com.termux/files/usr/lib/libSDL2_ttf-2.0.so.0',
    'libSDL2_ttf.so',
    'libSDL2_ttf-2.0.so.0'
  );
var
  I: Integer;
begin
  Result := False;
  if not Assigned(GGuiSDL) then Exit;
  if GGuiSDL.IsTTFInit then Exit(True);
  if GGuiSDL.TTFHandle = NilHandle then
  begin
    for I := 0 to High(TTF_CANDIDATES) do
    begin
      GGuiSDL.TTFHandle := LoadLibrary(TTF_CANDIDATES[I]);
      if GGuiSDL.TTFHandle <> NilHandle then Break;
    end;
    if GGuiSDL.TTFHandle = NilHandle then
    begin
      GGuiSDL.LastError := 'failed to load libSDL2_ttf';
      Exit(False);
    end;
    Pointer(GGuiSDL.pTTF_Init) := GetProcAddress(GGuiSDL.TTFHandle, 'TTF_Init');
    Pointer(GGuiSDL.pTTF_Quit) := GetProcAddress(GGuiSDL.TTFHandle, 'TTF_Quit');
    Pointer(GGuiSDL.pTTF_OpenFont) := GetProcAddress(GGuiSDL.TTFHandle, 'TTF_OpenFont');
    Pointer(GGuiSDL.pTTF_CloseFont) := GetProcAddress(GGuiSDL.TTFHandle, 'TTF_CloseFont');
    Pointer(GGuiSDL.pTTF_RenderText_Blended) := GetProcAddress(GGuiSDL.TTFHandle, 'TTF_RenderText_Blended');
    Pointer(GGuiSDL.pTTF_SizeText) := GetProcAddress(GGuiSDL.TTFHandle, 'TTF_SizeText');
    if not (Assigned(GGuiSDL.pTTF_Init) and Assigned(GGuiSDL.pTTF_OpenFont)) then
    begin
      UnloadLibrary(GGuiSDL.TTFHandle);
      GGuiSDL.TTFHandle := NilHandle;
      GGuiSDL.LastError := 'SDL_ttf missing functions';
      Exit(False);
    end;
  end;
  if not Assigned(GGuiSDL.pCreateTextureFromSurface) then
  begin
    Pointer(GGuiSDL.pCreateTextureFromSurface) := GetProcAddress(GGuiSDL.LibHandle, 'SDL_CreateTextureFromSurface');
    Pointer(GGuiSDL.pRenderCopy) := GetProcAddress(GGuiSDL.LibHandle, 'SDL_RenderCopy');
    Pointer(GGuiSDL.pDestroyTexture) := GetProcAddress(GGuiSDL.LibHandle, 'SDL_DestroyTexture');
    Pointer(GGuiSDL.pFreeSurface) := GetProcAddress(GGuiSDL.LibHandle, 'SDL_FreeSurface');
    if not (Assigned(GGuiSDL.pCreateTextureFromSurface) and
            Assigned(GGuiSDL.pRenderCopy) and
            Assigned(GGuiSDL.pDestroyTexture) and
            Assigned(GGuiSDL.pFreeSurface)) then
    begin
      GGuiSDL.LastError := 'SDL2 missing texture functions';
      Exit(False);
    end;
  end;
  if GGuiSDL.pTTF_Init() <> 0 then
  begin
    GGuiSDL.LastError := 'TTF_Init failed';
    Exit(False);
  end;
  GGuiSDL.IsTTFInit := True;
  Result := True;
end;

function GuiSDLEnsureImage: Boolean;
const
  IMG_CANDIDATES: array[0..3] of string = (
    '/data/data/com.termux/files/usr/lib/libSDL2_image-2.0.so',
    '/data/data/com.termux/files/usr/lib/libSDL2_image.so',
    'libSDL2_image-2.0.so',
    'libSDL2_image.so'
  );
var
  I: Integer;
begin
  Result := False;
  if not Assigned(GGuiSDL) then Exit;

  { SDL2 texture functions (idempotent — needed by loadTexture, drawTexture) }
  if not Assigned(GGuiSDL.pCreateTextureFromSurface) then
  begin
    Pointer(GGuiSDL.pCreateTextureFromSurface) := GetProcAddress(GGuiSDL.LibHandle, 'SDL_CreateTextureFromSurface');
    Pointer(GGuiSDL.pRenderCopy) := GetProcAddress(GGuiSDL.LibHandle, 'SDL_RenderCopy');
    Pointer(GGuiSDL.pDestroyTexture) := GetProcAddress(GGuiSDL.LibHandle, 'SDL_DestroyTexture');
    Pointer(GGuiSDL.pFreeSurface) := GetProcAddress(GGuiSDL.LibHandle, 'SDL_FreeSurface');
    if not (Assigned(GGuiSDL.pCreateTextureFromSurface) and
            Assigned(GGuiSDL.pRenderCopy) and
            Assigned(GGuiSDL.pDestroyTexture) and
            Assigned(GGuiSDL.pFreeSurface)) then
    begin
      GGuiSDL.LastError := 'SDL2 missing texture functions';
      Exit(False);
    end;
  end;

  if Assigned(GGuiSDL.pIMG_Load) then Exit(True);
  if GGuiSDL.ImageHandle = NilHandle then
  begin
    for I := 0 to High(IMG_CANDIDATES) do
    begin
      GGuiSDL.ImageHandle := LoadLibrary(IMG_CANDIDATES[I]);
      if GGuiSDL.ImageHandle <> NilHandle then Break;
    end;
    if GGuiSDL.ImageHandle = NilHandle then
    begin
      GGuiSDL.LastError := 'failed to load libSDL2_image';
      Exit(False);
    end;
    Pointer(GGuiSDL.pIMG_Load) := GetProcAddress(GGuiSDL.ImageHandle, 'IMG_Load');
    if not Assigned(GGuiSDL.pIMG_Load) then
    begin
      UnloadLibrary(GGuiSDL.ImageHandle);
      GGuiSDL.ImageHandle := NilHandle;
      GGuiSDL.LastError := 'SDL2_image missing IMG_Load';
      Exit(False);
    end;
  end;
  if not Assigned(GGuiSDL.pQueryTexture) then
  begin
    Pointer(GGuiSDL.pQueryTexture) := GetProcAddress(GGuiSDL.LibHandle, 'SDL_QueryTexture');
    if not Assigned(GGuiSDL.pQueryTexture) then
    begin
      GGuiSDL.LastError := 'SDL2 missing SDL_QueryTexture';
      Exit(False);
    end;
  end;
  Result := True;
end;

function GuiSDLEnsureMixer: Boolean;
const
  MIX_CANDIDATES: array[0..3] of string = (
    '/data/data/com.termux/files/usr/lib/libSDL2_mixer-2.0.so',
    '/data/data/com.termux/files/usr/lib/libSDL2_mixer.so',
    'libSDL2_mixer-2.0.so',
    'libSDL2_mixer.so'
  );
var
  I: Integer;
begin
  Result := False;
  if not Assigned(GGuiSDL) then Exit;
  if GGuiSDL.IsMixerInit then Exit(True);

  { Ensure base SDL2 loaded }
  if GGuiSDL.LibHandle = NilHandle then Exit;

  { Load SDL_RWFromFile from main lib (needed for Mix_LoadWAV_RW) }
  if not Assigned(GGuiSDL.pSDL_RWFromFile) then
  begin
    Pointer(GGuiSDL.pSDL_RWFromFile) := GetProcAddress(GGuiSDL.LibHandle, 'SDL_RWFromFile');
    if not Assigned(GGuiSDL.pSDL_RWFromFile) then
    begin
      GGuiSDL.LastError := 'SDL2 missing SDL_RWFromFile';
      Exit(False);
    end;
  end;

  { Load libSDL2_mixer }
  if GGuiSDL.MixerHandle = NilHandle then
  begin
    for I := 0 to High(MIX_CANDIDATES) do
    begin
      GGuiSDL.MixerHandle := LoadLibrary(MIX_CANDIDATES[I]);
      if GGuiSDL.MixerHandle <> NilHandle then Break;
    end;
    if GGuiSDL.MixerHandle = NilHandle then
    begin
      GGuiSDL.LastError := 'failed to load libSDL2_mixer';
      Exit(False);
    end;
    Pointer(GGuiSDL.pMix_OpenAudio)      := GetProcAddress(GGuiSDL.MixerHandle, 'Mix_OpenAudio');
    Pointer(GGuiSDL.pMix_CloseAudio)     := GetProcAddress(GGuiSDL.MixerHandle, 'Mix_CloseAudio');
    Pointer(GGuiSDL.pMix_LoadMUS)        := GetProcAddress(GGuiSDL.MixerHandle, 'Mix_LoadMUS');
    Pointer(GGuiSDL.pMix_PlayMusic)      := GetProcAddress(GGuiSDL.MixerHandle, 'Mix_PlayMusic');
    Pointer(GGuiSDL.pMix_PauseMusic)     := GetProcAddress(GGuiSDL.MixerHandle, 'Mix_PauseMusic');
    Pointer(GGuiSDL.pMix_ResumeMusic)    := GetProcAddress(GGuiSDL.MixerHandle, 'Mix_ResumeMusic');
    Pointer(GGuiSDL.pMix_HaltMusic)      := GetProcAddress(GGuiSDL.MixerHandle, 'Mix_HaltMusic');
    Pointer(GGuiSDL.pMix_FreeMusic)      := GetProcAddress(GGuiSDL.MixerHandle, 'Mix_FreeMusic');
    Pointer(GGuiSDL.pMix_LoadWAV_RW)     := GetProcAddress(GGuiSDL.MixerHandle, 'Mix_LoadWAV_RW');
    Pointer(GGuiSDL.pMix_PlayChannel)    := GetProcAddress(GGuiSDL.MixerHandle, 'Mix_PlayChannel');
    Pointer(GGuiSDL.pMix_FreeChunk)      := GetProcAddress(GGuiSDL.MixerHandle, 'Mix_FreeChunk');
    Pointer(GGuiSDL.pMix_GetMusicPosition):= GetProcAddress(GGuiSDL.MixerHandle, 'Mix_GetMusicPosition');
    Pointer(GGuiSDL.pMix_MusicDuration)  := GetProcAddress(GGuiSDL.MixerHandle, 'Mix_MusicDuration');
    Pointer(GGuiSDL.pMix_SetMusicPosition):= GetProcAddress(GGuiSDL.MixerHandle, 'Mix_SetMusicPosition');
    Pointer(GGuiSDL.pMix_VolumeMusic)    := GetProcAddress(GGuiSDL.MixerHandle, 'Mix_VolumeMusic');
    Pointer(GGuiSDL.pMix_PlayingMusic)   := GetProcAddress(GGuiSDL.MixerHandle, 'Mix_PlayingMusic');
    Pointer(GGuiSDL.pMix_PausedMusic)    := GetProcAddress(GGuiSDL.MixerHandle, 'Mix_PausedMusic');
    if not (Assigned(GGuiSDL.pMix_OpenAudio) and
            Assigned(GGuiSDL.pMix_LoadMUS) and
            Assigned(GGuiSDL.pMix_LoadWAV_RW) and
            Assigned(GGuiSDL.pMix_PlayChannel)) then
    begin
      UnloadLibrary(GGuiSDL.MixerHandle);
      GGuiSDL.MixerHandle := NilHandle;
      GGuiSDL.LastError := 'SDL2_mixer missing core functions';
      Exit(False);
    end;
  end;

  { Open audio: 44100 Hz, AUDIO_S16LSB ($8010), stereo, 2048 chunk }
  if GGuiSDL.pMix_OpenAudio(44100, UInt16($8010), 2, 2048) <> 0 then
  begin
    GGuiSDL.LastError := 'Mix_OpenAudio failed (set SDL_AUDIODRIVER=dummy for headless)';
    Exit(False);
  end;

  GGuiSDL.IsMixerInit := True;
  Result := True;
end;

{ v1.10.0: Hi-DPI scale helpers — must be before first use }
function Gui2DetectDPI: Double;
var
  DDpi: Single;
  EnvVal: string;
begin
  Result := 1.0;
  if not Assigned(GGuiSDL) then Exit;
  EnvVal := GetEnvironmentVariable('PASCAK_GUI2_SCALE');
  if EnvVal <> '' then
  begin
    try
      Result := StrToFloat(EnvVal);
    except
      Result := 1.0;
    end;
    Exit;
  end;
  if not Assigned(GGuiSDL.pGetDisplayDPI) then Exit;
  DDpi := 96.0;
  try
    if GGuiSDL.pGetDisplayDPI(0, @DDpi, nil, nil) = 0 then
      if DDpi > 0 then
        Result := DDpi / 96.0;
  except
  end;
end;

function Gui2Scale(const V: Integer): Integer; inline;
begin
  if Assigned(GGuiSDL) and GGuiSDL.FAutoScale then
    Result := Round(V * GGuiSDL.FDPIScale)
  else
    Result := V;
end;

function Gui2Unscale(const V: Int32): Integer; inline;
begin
  if Assigned(GGuiSDL) and GGuiSDL.FAutoScale and (GGuiSDL.FDPIScale > 0) then
    Result := Round(V / GGuiSDL.FDPIScale)
  else
    Result := V;
end;


function GuiSDLEnsureInit: Boolean;
begin
  Result := False;
  if not Assigned(GGuiSDL) then GGuiSDL := TGuiSDLState.Create;
  if GGuiSDL.IsInit then Exit(True);
  if not GuiSDLLoadLib(GGuiSDL) then
  begin
    GGuiSDL.LastError := 'failed to load libSDL2';
    Exit(False);
  end;
  if GGuiSDL.pInit(SDL_INIT_VIDEO) <> 0 then
  begin
    GGuiSDL.LastError := 'SDL_Init: ' + string(AnsiString(GGuiSDL.pGetError()));
    Exit(False);
  end;
  
  GGuiSDL.IsInit := True;
  GGuiSDL.IsClosed := False;
  GGuiSDL.FDPIScale := Gui2DetectDPI;
  Result := True;
end;

function Native_Gui2_Init(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if not GuiSDLEnsureInit then
  begin
    errMSG.callerror(144, 'gui2.init: ' + GGuiSDL.LastError,
                     errMSG.xrow, errMSG.xcol);
    Exit(TValue.CreateBool(False));
  end;
  Result := TValue.CreateBool(True);
end;

procedure GuiFocusWindowByID(ID: Integer);
var
  Idx: Integer;
  W: TGuiSDLWindow;
begin
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Windows)) then Exit;
  Idx := GGuiSDL.Windows.IndexOf(ID);
  if Idx < 0 then Exit;
  W := GGuiSDL.Windows.Data[Idx];
  if not Assigned(W) then Exit;
  GGuiSDL.FocusedWindowID := ID;
  GGuiSDL.Window := W.Window;
  GGuiSDL.Renderer := W.Renderer;
  GGuiSDL.EventBuf := W.EventBuf;
end;

function GuiCurrentWindow: TGuiSDLWindow;
var Idx: Integer;
begin
  Result := nil;
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Windows)) then Exit;
  Idx := GGuiSDL.Windows.IndexOf(GGuiSDL.FocusedWindowID);
  if Idx < 0 then Exit;
  Result := GGuiSDL.Windows.Data[Idx];
end;

{ v1.10.0: Hi-DPI API }
function Native_Gui2_GetScale(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if not Assigned(GGuiSDL) then Exit(TValue.CreateNum(1.0));
  { v1.10.0: lazy DPI detect (GuiSDLEnsureInit may not have run yet if
    script calls getScale before first window/font op) }
  if (GGuiSDL.FDPIScale = 1.0) and Assigned(GGuiSDL.pGetDisplayDPI) then
    GGuiSDL.FDPIScale := Gui2DetectDPI;
  Result := TValue.CreateNum(GGuiSDL.FDPIScale);
end;

function Native_Gui2_SetAutoScale(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if not Assigned(GGuiSDL) then Exit(TValue.CreateBool(False));
  if (Args.Count < 1) or (not Assigned(TValue(Args[0]))) then Exit(TValue.CreateBool(False));
  GGuiSDL.FAutoScale := TValue(Args[0]).IsTrue;
  Result := TValue.CreateBool(True);
end;

function Native_Gui2_GetAutoScale(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if not Assigned(GGuiSDL) then Exit(TValue.CreateBool(False));
  Result := TValue.CreateBool(GGuiSDL.FAutoScale);
end;


function Native_Gui2_NewWindow(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Title: string;
  W, H, ID: Integer;
  NewWin, NewRen: Pointer;
  Entry: TGuiSDLWindow;
begin
  Result := TValue.CreateNum(0);
  if (Args.Count < 1) or (Args.Count > 3) then Exit;
  if TValue(Args[0]).DataType <> dtString then Exit;
  if not GuiSDLEnsureInit then Exit;
  if not Assigned(GGuiSDL) or not Assigned(GGuiSDL.Windows) then Exit;
  Title := TValue(Args[0]).StrVal;
  W := 800; H := 600;
  if (Args.Count >= 2) and (TValue(Args[1]).DataType = dtNumeric) then
    W := Trunc(TValue(Args[1]).NumVal);
  if (Args.Count >= 3) and (TValue(Args[2]).DataType = dtNumeric) then
    H := Trunc(TValue(Args[2]).NumVal);
  if W <= 0 then W := 800;
  if H <= 0 then H := 600;
  NewWin := GGuiSDL.pCreateWindow(PAnsiChar(AnsiString(Title)),
    SDL_WINDOWPOS_UNDEFINED, SDL_WINDOWPOS_UNDEFINED,
    Int32(Gui2Scale(W)), Int32(Gui2Scale(H)), SDL_WINDOW_SHOWN);
  if not Assigned(NewWin) then Exit;
  { v1.11.30: remove VSYNC -- Termux:X11 doesn't emit VSYNC signal,
    RenderPresent would block indefinitely. gui2.delay(16) provides pacing. }
  NewRen := GGuiSDL.pCreateRenderer(NewWin, -1,
    SDL_RENDERER_ACCELERATED);
  if not Assigned(NewRen) then
  begin
    try GGuiSDL.pDestroyWindow(NewWin); except end;
    Exit;
  end;
  Entry := TGuiSDLWindow.Create(NewWin, NewRen, W, H, Title);
  GetMem(Entry.EventBuf, 64);
  FillChar(Entry.EventBuf^, 64, 0);
  ID := GGuiSDL.NextWindowID;
  Inc(GGuiSDL.NextWindowID);
  GGuiSDL.Windows.Add(ID, Entry);
  GuiFocusWindowByID(ID);
  Result := TValue.CreateNum(ID);
end;

function Native_Gui2_FocusWindow(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var ID, Idx: Integer;
begin
  Result := TValue.CreateBool(False);
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then Exit;
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Windows)) then Exit;
  ID := Trunc(TValue(Args[0]).NumVal);
  Idx := GGuiSDL.Windows.IndexOf(ID);
  if Idx < 0 then Exit;
  if GGuiSDL.Windows.Data[Idx].IsClosed then Exit;
  GuiFocusWindowByID(ID);
  Result := TValue.CreateBool(True);
end;

function Native_Gui2_CloseWindow(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var ID, Idx: Integer; W: TGuiSDLWindow;
begin
  Result := TValue.CreateBool(False);
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then Exit;
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Windows)) then Exit;
  ID := Trunc(TValue(Args[0]).NumVal);
  Idx := GGuiSDL.Windows.IndexOf(ID);
  if Idx < 0 then Exit;
  W := GGuiSDL.Windows.Data[Idx];
  GGuiSDL.Windows.Delete(Idx);
  if Assigned(W) then
  begin
    if Assigned(W.Renderer) and Assigned(GGuiSDL.pDestroyRenderer) then
      try GGuiSDL.pDestroyRenderer(W.Renderer); except end;
    if Assigned(W.Window) and Assigned(GGuiSDL.pDestroyWindow) then
      try GGuiSDL.pDestroyWindow(W.Window); except end;
    W.Free;
  end;
  if GGuiSDL.FocusedWindowID = ID then
  begin
    GGuiSDL.FocusedWindowID := 0;
    GGuiSDL.Window := nil;
    GGuiSDL.Renderer := nil;
    GGuiSDL.EventBuf := nil;
    if GGuiSDL.Windows.Count > 0 then
      GuiFocusWindowByID(GGuiSDL.Windows.Keys[0]);
  end;
  Result := TValue.CreateBool(True);
end;

function Native_Gui2_ListWindows(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var Arr: TValueList; I: Integer;
begin
  Arr := TValueList.Create(True);
  try
    if Assigned(GGuiSDL) and Assigned(GGuiSDL.Windows) then
      for I := 0 to GGuiSDL.Windows.Count - 1 do
        Arr.Add(TValue.CreateNum(GGuiSDL.Windows.Keys[I]));
    Result := TValue.CreateArray(Arr);
  except
    Arr.Free;
    raise;
  end;
end;

function Native_Gui2_GetFocusedWindow(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if not Assigned(GGuiSDL) then Exit(TValue.CreateNum(0));
  Result := TValue.CreateNum(GGuiSDL.FocusedWindowID);
end;

{ v1.11.52: error helper -- writes to GGuiSDL or bootstrap fallback }
var GuiBootstrapLastError: string = '';

procedure GuiSetErr(const Msg: string);
begin
  if Assigned(GGuiSDL) then GGuiSDL.LastError := Msg
  else GuiBootstrapLastError := Msg;
end;

function Native_Gui2_Window(Args: TObjectList; CallEnv: TSymbolTable): TValue;
{ Backward-compat: creates primary window. Uses NewWindow internally. }
var InnerRet: TValue;
begin
  Result := TValue.CreateBool(False);
  if (Args.Count <> 3) then
  begin
    errMSG.callerror(140, 'gui2.window(title, width, height)',
                     errMSG.xrow, errMSG.xcol);
    Exit;
  end;
  if Assigned(GGuiSDL) and Assigned(GGuiSDL.Windows) and (GGuiSDL.Windows.Count > 0) then
  begin
    errMSG.callerror(144,
      'gui2.window: window already exists (use gui2.newWindow for additional)',
      errMSG.xrow, errMSG.xcol);
    Exit;
  end;
  InnerRet := Native_Gui2_NewWindow(Args, CallEnv);
  try
    Result := TValue.CreateBool(InnerRet.NumVal > 0);
  finally
    InnerRet.Free;
  end;
end;

function GuiKeyName(KeyCode: Int32): string;
begin
  case KeyCode of
    27:         Result := 'ESC';
    13:         Result := 'ENTER';
    32:         Result := 'SPACE';
    8:          Result := 'BACKSPACE';
    9:          Result := 'TAB';
    127:        Result := 'DELETE';
    1073741906: Result := 'UP';
    1073741905: Result := 'DOWN';
    1073741904: Result := 'LEFT';
    1073741903: Result := 'RIGHT';
    1073741898: Result := 'HOME';
    1073741901: Result := 'END';
    1073741882: Result := 'F1';
    1073741883: Result := 'F2';
    1073741884: Result := 'F3';
    1073741885: Result := 'F4';
    1073741886: Result := 'F5';
    1073741887: Result := 'F6';
    1073741888: Result := 'F7';
    1073741889: Result := 'F8';
    1073741890: Result := 'F9';
    1073741891: Result := 'F10';
    1073741892: Result := 'F11';
    1073741893: Result := 'F12';
    1073742048: Result := 'LCTRL';
    1073742049: Result := 'LSHIFT';
    1073742050: Result := 'LALT';
  else
    if (KeyCode >= 97) and (KeyCode <= 122) then
      Result := UpperCase(Chr(KeyCode))
    else if (KeyCode >= 48) and (KeyCode <= 57) then
      Result := Chr(KeyCode)
    else
      Result := 'unknown:' + IntToStr(KeyCode);
  end;
end;

{ v1.11.15: forward declaration — definition later in file }
function GuiFindWidget(ID: Integer): TGuiWidget; forward;

{ v1.11.15: gui2.widgetSetPos(id, x, y) }
{ v1.11.42: gui2.layoutFlow(x, y, maxWidth, [ids], spacing) -> count placed }
function Native_Gui2_LayoutFlow(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  X0, Y0, MaxW, Spacing, I, CurX, CurY, RowH, Placed: Integer;
  W: TGuiWidget;
begin
  Result := TValue.CreateNum(0);
  if Args.Count <> 5 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  if TValue(Args[1]).DataType <> dtNumeric then Exit;
  if TValue(Args[2]).DataType <> dtNumeric then Exit;
  if TValue(Args[3]).DataType <> dtArray then Exit;
  if TValue(Args[4]).DataType <> dtNumeric then Exit;
  X0 := Trunc(TValue(Args[0]).NumVal);
  Y0 := Trunc(TValue(Args[1]).NumVal);
  MaxW := Trunc(TValue(Args[2]).NumVal);
  Spacing := Trunc(TValue(Args[4]).NumVal);
  CurX := X0; CurY := Y0; RowH := 0; Placed := 0;
  for I := 0 to TValue(Args[3]).ArrayVal.Count - 1 do
    if Assigned(TValue(Args[3]).ArrayVal[I]) and
       (TValue(Args[3]).ArrayVal[I].DataType = dtNumeric) then
    begin
      W := GuiFindWidget(Trunc(TValue(Args[3]).ArrayVal[I].NumVal));
      if Assigned(W) then
      begin
        if (CurX > X0) and (MaxW > 0) and (CurX + W.W > X0 + MaxW) then
        begin
          CurX := X0;
          CurY := CurY + RowH + Spacing;
          RowH := 0;
        end;
        W.X := CurX;
        W.Y := CurY;
        if W.H > RowH then RowH := W.H;
        CurX := CurX + W.W + Spacing;
        Placed := Placed + 1;
      end;
    end;
  Result := TValue.CreateNum(Placed);
end;

{ v1.11.42: gui2.layoutGrid(x, y, cols, [ids], spacing) -> count placed }
function Native_Gui2_LayoutGrid(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  X0, Y0, Cols, Spacing, I, Placed, Col, Row, MaxW, MaxH: Integer;
  W: TGuiWidget;
begin
  Result := TValue.CreateNum(0);
  if Args.Count <> 5 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  if TValue(Args[1]).DataType <> dtNumeric then Exit;
  if TValue(Args[2]).DataType <> dtNumeric then Exit;
  if TValue(Args[3]).DataType <> dtArray then Exit;
  if TValue(Args[4]).DataType <> dtNumeric then Exit;
  X0 := Trunc(TValue(Args[0]).NumVal);
  Y0 := Trunc(TValue(Args[1]).NumVal);
  Cols := Trunc(TValue(Args[2]).NumVal);
  if Cols < 1 then Cols := 1;
  Spacing := Trunc(TValue(Args[4]).NumVal);
  MaxW := 0; MaxH := 0;
  for I := 0 to TValue(Args[3]).ArrayVal.Count - 1 do
    if Assigned(TValue(Args[3]).ArrayVal[I]) and
       (TValue(Args[3]).ArrayVal[I].DataType = dtNumeric) then
    begin
      W := GuiFindWidget(Trunc(TValue(Args[3]).ArrayVal[I].NumVal));
      if Assigned(W) then
      begin
        if W.W > MaxW then MaxW := W.W;
        if W.H > MaxH then MaxH := W.H;
      end;
    end;
  Placed := 0; Col := 0; Row := 0;
  for I := 0 to TValue(Args[3]).ArrayVal.Count - 1 do
    if Assigned(TValue(Args[3]).ArrayVal[I]) and
       (TValue(Args[3]).ArrayVal[I].DataType = dtNumeric) then
    begin
      W := GuiFindWidget(Trunc(TValue(Args[3]).ArrayVal[I].NumVal));
      if Assigned(W) then
      begin
        W.X := X0 + Col * (MaxW + Spacing);
        W.Y := Y0 + Row * (MaxH + Spacing);
        Placed := Placed + 1;
        Col := Col + 1;
        if Col >= Cols then begin Col := 0; Row := Row + 1; end;
      end;
    end;
  Result := TValue.CreateNum(Placed);
end;

{ v1.11.43: gui2.widgetSetColors(id, bgR, bgG, bgB, fgR, fgG, fgB) -> bool }
function Native_Gui2_WidgetSetColors(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 7 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  W.BgR := UInt8(Trunc(TValue(Args[1]).NumVal));
  W.BgG := UInt8(Trunc(TValue(Args[2]).NumVal));
  W.BgB := UInt8(Trunc(TValue(Args[3]).NumVal));
  W.FgR := UInt8(Trunc(TValue(Args[4]).NumVal));
  W.FgG := UInt8(Trunc(TValue(Args[5]).NumVal));
  W.FgB := UInt8(Trunc(TValue(Args[6]).NumVal));
  Result := TValue.CreateBool(True);
end;

{ v1.11.43: gui2.widgetSetHoverColor(id, r, g, b) -> bool }
function Native_Gui2_WidgetSetHoverColor(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 4 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  W.HoverR := UInt8(Trunc(TValue(Args[1]).NumVal));
  W.HoverG := UInt8(Trunc(TValue(Args[2]).NumVal));
  W.HoverB := UInt8(Trunc(TValue(Args[3]).NumVal));
  Result := TValue.CreateBool(True);
end;

{ v1.11.43: gui2.widgetGetColors(id) -> dict }
function Native_Gui2_WidgetGetColors(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget; D: TDictValue;
begin
  Result := TValue.CreateNull;
  if Args.Count <> 1 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  D := TDictValue.Create;
  try
    D.SetValue('bg_r', TValue.CreateNum(W.BgR));
    D.SetValue('bg_g', TValue.CreateNum(W.BgG));
    D.SetValue('bg_b', TValue.CreateNum(W.BgB));
    D.SetValue('fg_r', TValue.CreateNum(W.FgR));
    D.SetValue('fg_g', TValue.CreateNum(W.FgG));
    D.SetValue('fg_b', TValue.CreateNum(W.FgB));
    D.SetValue('hover_r', TValue.CreateNum(W.HoverR));
    D.SetValue('hover_g', TValue.CreateNum(W.HoverG));
    D.SetValue('hover_b', TValue.CreateNum(W.HoverB));
    Result := TValue.CreateDict(D);
  except
    D.Free;
    raise;
  end;
end;

function Native_Gui2_WidgetSetPos(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 3 then Exit;
  if (TValue(Args[0]).DataType <> dtNumeric) then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  W.X := Trunc(TValue(Args[1]).NumVal);
  W.Y := Trunc(TValue(Args[2]).NumVal);
  Result := TValue.CreateBool(True);
end;

{ v1.11.15: gui2.widgetSetSize(id, w, h) }
function Native_Gui2_WidgetSetSize(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 3 then Exit;
  if (TValue(Args[0]).DataType <> dtNumeric) then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  W.W := Trunc(TValue(Args[1]).NumVal);
  W.H := Trunc(TValue(Args[2]).NumVal);
  Result := TValue.CreateBool(True);
end;

{ v1.11.15: gui2.widgetSetVisible(id, bool) }
function Native_Gui2_WidgetSetVisible(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 2 then Exit;
  if (TValue(Args[0]).DataType <> dtNumeric) then Exit;
  if (TValue(Args[1]).DataType <> dtBoolean) then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  W.Visible := TValue(Args[1]).BoolVal;
  Result := TValue.CreateBool(True);
end;

{ v1.11.15: gui2.widgetSetEnabled(id, bool) }
function Native_Gui2_WidgetSetEnabled(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 2 then Exit;
  if (TValue(Args[0]).DataType <> dtNumeric) then Exit;
  if (TValue(Args[1]).DataType <> dtBoolean) then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  W.Enabled := TValue(Args[1]).BoolVal;
  Result := TValue.CreateBool(True);
end;

{ v1.11.15: gui2.widgetGetBounds(id) -> {x, y, w, h} or null }
function Native_Gui2_WidgetGetBounds(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget; D: TDictValue;
begin
  Result := TValue.CreateNull;
  if Args.Count <> 1 then Exit;
  if (TValue(Args[0]).DataType <> dtNumeric) then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  D := TDictValue.Create;
  try
    D.SetValue('x', TValue.CreateNum(W.X));
    D.SetValue('y', TValue.CreateNum(W.Y));
    D.SetValue('w', TValue.CreateNum(W.W));
    D.SetValue('h', TValue.CreateNum(W.H));
    Result := TValue.CreateDict(D);
  except
    D.Free;
    raise;
  end;
end;

{ v1.11.15: gui2.widgetDestroy(id) -> bool }
function Native_Gui2_WidgetDestroy(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  I, J, ID: Integer;
  W: TGuiSDLWindow;
  Widget: TGuiWidget;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 1 then Exit;
  if (TValue(Args[0]).DataType <> dtNumeric) then Exit;
  ID := Trunc(TValue(Args[0]).NumVal);
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Windows)) then Exit;
  for I := 0 to GGuiSDL.Windows.Count - 1 do
  begin
    W := GGuiSDL.Windows.Data[I];
    if not Assigned(W) or not Assigned(W.Widgets) then Continue;
    for J := 0 to W.Widgets.Count - 1 do
    begin
      Widget := TGuiWidget(W.Widgets[J]);
      if Widget.ID = ID then
      begin
        W.Widgets.Delete(J);
        Result := TValue.CreateBool(True);
        Exit;
      end;
    end;
  end;
end;

{ v1.11.15: find widget by ID across all windows }
function GuiFindWidget(ID: Integer): TGuiWidget;
var
  I, J: Integer;
  W: TGuiSDLWindow;
begin
  Result := nil;
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Windows)) then Exit;
  for I := 0 to GGuiSDL.Windows.Count - 1 do
  begin
    W := GGuiSDL.Windows.Data[I];
    if not Assigned(W) or not Assigned(W.Widgets) then Continue;
    for J := 0 to W.Widgets.Count - 1 do
      if TGuiWidget(W.Widgets[J]).ID = ID then
      begin
        Result := TGuiWidget(W.Widgets[J]);
        Exit;
      end;
  end;
end;

{ v1.11.15: gui2.placeholder(x, y, w, h, [r], [g], [b], [a]) -> widget id }
function Native_Gui2_Placeholder(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  W: TGuiSDLWindow;
  Widget: TGuiPlaceholderWidget;
  X, Y, WW, HH, ID: Integer;
  R, G, B, A: Integer;
begin
  Result := TValue.CreateNum(0);
  if (Args.Count < 4) or (Args.Count > 8) then Exit;
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Windows)) then Exit;
  X := Trunc(TValue(Args[0]).NumVal);
  Y := Trunc(TValue(Args[1]).NumVal);
  WW := Trunc(TValue(Args[2]).NumVal);
  HH := Trunc(TValue(Args[3]).NumVal);
  R := 200; G := 100; B := 150; A := 255;
  if (Args.Count >= 5) and (TValue(Args[4]).DataType = dtNumeric) then R := Trunc(TValue(Args[4]).NumVal);
  if (Args.Count >= 6) and (TValue(Args[5]).DataType = dtNumeric) then G := Trunc(TValue(Args[5]).NumVal);
  if (Args.Count >= 7) and (TValue(Args[6]).DataType = dtNumeric) then B := Trunc(TValue(Args[6]).NumVal);
  if (Args.Count >= 8) and (TValue(Args[7]).DataType = dtNumeric) then A := Trunc(TValue(Args[7]).NumVal);
  W := GuiCurrentWindow;
  if not Assigned(W) or not Assigned(W.Widgets) then Exit;
  ID := GGuiSDL.NextWidgetID;
  Inc(GGuiSDL.NextWidgetID);
  Widget := TGuiPlaceholderWidget.Create(ID, W,
    X, Y, WW, HH, UInt8(R), UInt8(G), UInt8(B), UInt8(A));
  W.Widgets.Add(Widget);
  Result := TValue.CreateNum(ID);
end;

{ v1.11.15: gui2.widgetCount() -> number of widgets in focused window }
function Native_Gui2_WidgetCount(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiSDLWindow;
begin
  Result := TValue.CreateNum(0);
  if not Assigned(GGuiSDL) then Exit;
  W := GuiCurrentWindow;
  if not Assigned(W) or not Assigned(W.Widgets) then Exit;
  Result := TValue.CreateNum(W.Widgets.Count);
end;

{ v1.11.15: gui2.widgetsDraw() — draw all widgets in focused window }
function Native_Gui2_WidgetsDraw(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  W: TGuiSDLWindow;
  I: Integer;
begin
  Result := TValue.CreateBool(False);
  if not Assigned(GGuiSDL) then Exit;
  W := GuiCurrentWindow;
  if not Assigned(W) or not Assigned(W.Widgets) then Exit;
  { v1.11.33: two-pass -- regular draws first, then popup layer }
  { v1.12.6: skip ScrollManaged widgets (rendered by their container) }
  for I := 0 to W.Widgets.Count - 1 do
    if not TGuiWidget(W.Widgets[I]).ScrollManaged then
      TGuiWidget(W.Widgets[I]).Draw(GGuiSDL);
  for I := 0 to W.Widgets.Count - 1 do
    if not TGuiWidget(W.Widgets[I]).ScrollManaged then
      TGuiWidget(W.Widgets[I]).DrawPopup(GGuiSDL);
  { v1.12.3: alert modal drawn last (topmost) }
  if Assigned(GGuiSDL.ActiveAlert) then
    GGuiSDL.ActiveAlert.Draw(GGuiSDL);
  Result := TValue.CreateBool(True);
end;

{ v1.11.14: gui2.keyDown(name) -> bool — persistent key state }
function Native_Gui2_KeyDown(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Name: string;
begin
  Result := TValue.CreateBool(False);
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then Exit;
  if not Assigned(GGuiSDL) then Exit;
  if not Assigned(GGuiSDL.PressedKeys) then Exit;
  Name := UpperCase(Trim(TValue(Args[0]).StrVal));
  Result := TValue.CreateBool(GGuiSDL.PressedKeys.IndexOf(Name) >= 0);
end;

{ v1.11.14: gui2.textInputEnabled(bool) — toggle SDL_StartTextInput }
function Native_Gui2_TextInputEnabled(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Enable: Boolean;
begin
  Result := TValue.CreateBool(False);
  if (Args.Count <> 1) then Exit;
  if (TValue(Args[0]).DataType <> dtBoolean) then Exit;
  if not Assigned(GGuiSDL) then Exit;
  Enable := TValue(Args[0]).BoolVal;
  if Enable then
  begin
    if Assigned(GGuiSDL.pStartTextInput) then GGuiSDL.pStartTextInput();
  end
  else
  begin
    if Assigned(GGuiSDL.pStopTextInput) then GGuiSDL.pStopTextInput();
  end;
  GGuiSDL.TextInputActive := Enable;
  Result := TValue.CreateBool(True);
end;

{ v1.11.24: sync per-widget Focused from W.FocusedWidgetID }
procedure GuiSyncFocused(W: TGuiSDLWindow);
var
  I: Integer;
begin
  if not Assigned(W) or not Assigned(W.Widgets) then Exit;
  for I := 0 to W.Widgets.Count - 1 do
    TGuiWidget(W.Widgets[I]).Focused :=
      (TGuiWidget(W.Widgets[I]).ID = W.FocusedWidgetID);
end;

{ v1.11.17: focus next/prev widget (Tab navigation) }
procedure GuiFocusNext(Reverse: Boolean);
var
  Idx, I, CurIdx, StartIdx: Integer;
  W: TGuiSDLWindow;
begin
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Windows)) then Exit;
  Idx := GGuiSDL.Windows.IndexOf(GGuiSDL.FocusedWindowID);
  if Idx < 0 then Exit;
  W := GGuiSDL.Windows.Data[Idx];
  if not Assigned(W) or not Assigned(W.Widgets) then Exit;
  if W.Widgets.Count = 0 then Exit;
  { find current focused widget index in list }
  CurIdx := -1;
  for I := 0 to W.Widgets.Count - 1 do
    if TGuiWidget(W.Widgets[I]).ID = W.FocusedWidgetID then
    begin
      CurIdx := I;
      Break;
    end;
  { iterate next focusable }
  for I := 1 to W.Widgets.Count do
  begin
    if Reverse then
      StartIdx := (CurIdx - I + W.Widgets.Count) mod W.Widgets.Count
    else
      StartIdx := (CurIdx + I) mod W.Widgets.Count;
    if CurIdx < 0 then StartIdx := I - 1;
    if StartIdx < 0 then StartIdx := W.Widgets.Count + StartIdx;
    if (StartIdx >= 0) and (StartIdx < W.Widgets.Count) then
      if TGuiWidget(W.Widgets[StartIdx]).Focusable and
         TGuiWidget(W.Widgets[StartIdx]).Visible and
         TGuiWidget(W.Widgets[StartIdx]).Enabled then
      begin
        W.FocusedWidgetID := TGuiWidget(W.Widgets[StartIdx]).ID;
        GuiSyncFocused(W);
        Exit;
      end;
  end;
end;

{ v1.11.17: dispatch key event to focused widget }
procedure GuiDispatchKey(const Key: string; Down: Boolean);
var
  Idx: Integer;
  W: TGuiSDLWindow;
  Target: TGuiWidget;
begin
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Windows)) then Exit;
  Idx := GGuiSDL.Windows.IndexOf(GGuiSDL.FocusedWindowID);
  if Idx < 0 then Exit;
  W := GGuiSDL.Windows.Data[Idx];
  { v1.12.3: route all keys to alert modal if active }
  if Assigned(GGuiSDL.ActiveAlert) then
  begin
    GGuiSDL.ActiveAlert.HandleKey(Key, Down);
    Exit;
  end;
  if not Assigned(W) or (W.FocusedWidgetID = 0) then Exit;
  Target := GuiFindWidget(W.FocusedWidgetID);
  if not Assigned(Target) then Exit;
  if not Target.Visible or not Target.Enabled then Exit;
  Target.HandleKey(Key, Down);
end;

{ v1.11.17: dispatch text input to focused widget }
procedure GuiDispatchText(const UTF8: string);
var
  Idx: Integer;
  W: TGuiSDLWindow;
  Target: TGuiWidget;
begin
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Windows)) then Exit;
  Idx := GGuiSDL.Windows.IndexOf(GGuiSDL.FocusedWindowID);
  if Idx < 0 then Exit;
  W := GGuiSDL.Windows.Data[Idx];
  if not Assigned(W) or (W.FocusedWidgetID = 0) then Exit;
  Target := GuiFindWidget(W.FocusedWidgetID);
  if not Assigned(Target) then Exit;
  if not Target.Visible or not Target.Enabled then Exit;
  Target.HandleText(UTF8);
end;

{ v1.11.16: hit-test topmost widget at (MX, MY) in focused window }
function GuiHitTest(MX, MY: Integer): TGuiWidget;
var
  Idx, I: Integer;
  W: TGuiSDLWindow;
  Widget: TGuiWidget;
begin
  Result := nil;
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Windows)) then Exit;
  Idx := GGuiSDL.Windows.IndexOf(GGuiSDL.FocusedWindowID);
  if Idx < 0 then Exit;
  W := GGuiSDL.Windows.Data[Idx];
  if not Assigned(W) or not Assigned(W.Widgets) then Exit;
  { v1.11.16: topmost first -- iterate reverse (z-order) }
  for I := W.Widgets.Count - 1 downto 0 do
  begin
    Widget := TGuiWidget(W.Widgets[I]);
    if not Widget.Visible or not Widget.Enabled then Continue;
    if Widget.ScrollManaged then Continue;  { v1.12.6: hit via container only }
    if (MX >= Widget.X) and (MX < Widget.X + Widget.W) and
       (MY >= Widget.Y) and (MY < Widget.Y + Widget.H) then
    begin
      Result := Widget;
      Exit;
    end;
  end;
end;

{ v1.11.19: update Hovered flag on all widgets (called from mousemove) }
procedure GuiUpdateHover(MX, MY: Integer);
var
  Idx, I: Integer;
  W: TGuiSDLWindow;
  Widget: TGuiWidget;
begin
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Windows)) then Exit;
  Idx := GGuiSDL.Windows.IndexOf(GGuiSDL.FocusedWindowID);
  if Idx < 0 then Exit;
  W := GGuiSDL.Windows.Data[Idx];
  if not Assigned(W) or not Assigned(W.Widgets) then Exit;
  for I := 0 to W.Widgets.Count - 1 do
  begin
    Widget := TGuiWidget(W.Widgets[I]);
    if not Widget.Visible or not Widget.Enabled then
    begin
      Widget.Hovered := False;
      Continue;
    end;
    Widget.Hovered := (MX >= Widget.X) and (MX < Widget.X + Widget.W) and
                      (MY >= Widget.Y) and (MY < Widget.Y + Widget.H);
  end;
end;

{ v1.11.16: dispatch mouse event to captured widget or hit-test }
{ v1.11.33: hit-test open ComboBox popup (popup extends beyond widget box) }
function GuiComboPopupHitTest(MX, MY: Integer): TGuiComboBox;
var
  Idx, I: Integer;
  W: TGuiSDLWindow;
  Combo: TGuiComboBox;
begin
  Result := nil;
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Windows)) then Exit;
  Idx := GGuiSDL.Windows.IndexOf(GGuiSDL.FocusedWindowID);
  if Idx < 0 then Exit;
  W := GGuiSDL.Windows.Data[Idx];
  if not Assigned(W) or not Assigned(W.Widgets) then Exit;
  { iterate reverse for topmost first }
  for I := W.Widgets.Count - 1 downto 0 do
  begin
    if not (TGuiWidget(W.Widgets[I]) is TGuiComboBox) then Continue;
    Combo := TGuiComboBox(W.Widgets[I]);
    if Combo.Visible and Combo.Enabled and Combo.PopupContains(MX, MY) then
    begin
      Result := Combo;
      Exit;
    end;
  end;
end;

procedure GuiDispatchMouse(MX, MY, Btn: Integer; Down: Boolean);
var
  Idx: Integer;
  W: TGuiSDLWindow;
  Target: TGuiWidget;
  PopupCombo: TGuiComboBox;
begin
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Windows)) then Exit;
  Idx := GGuiSDL.Windows.IndexOf(GGuiSDL.FocusedWindowID);
  if Idx < 0 then Exit;
  W := GGuiSDL.Windows.Data[Idx];
  if not Assigned(W) then Exit;
  { v1.12.3: route all mouse events to alert modal if active }
  if Assigned(GGuiSDL.ActiveAlert) then
  begin
    GGuiSDL.ActiveAlert.HandleMouse(MX, MY, Btn, Down);
    Exit;
  end;
  { v1.11.33: route mousemove/down to open ComboBox popup first }
  PopupCombo := nil;
  if (Btn = 0) or Down then
    PopupCombo := GuiComboPopupHitTest(MX, MY);
  if Assigned(PopupCombo) then
  begin
    if Btn = 0 then
      PopupCombo.HandleMouse(MX, MY, 0, Down)
    else
      PopupCombo.HandleMouse(MX, MY, Btn, True);
    Exit;
  end;
  { v1.11.16: route to captured widget first (drag) }
  if W.MouseCaptureID > 0 then
  begin
    Target := GuiFindWidget(W.MouseCaptureID);
    if Assigned(Target) then
    begin
      Target.HandleMouse(MX, MY, Btn, Down);
      if not Down then
        W.MouseCaptureID := 0;
      Exit;
    end
    else
      W.MouseCaptureID := 0;
  end;
  { v1.11.16: no capture -- hit-test }
  Target := GuiHitTest(MX, MY);
  if Assigned(Target) then
  begin
    if Target.HandleMouse(MX, MY, Btn, Down) then
    begin
      if Down then
        W.MouseCaptureID := Target.ID;
      W.FocusedWidgetID := Target.ID;
      GuiSyncFocused(W);
    end;
  end;
end;

{ v1.11.16: gui2.widgetGetClicks(id) -> num }
function Native_Gui2_WidgetGetClicks(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateNum(0);
  if Args.Count <> 1 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  Result := TValue.CreateNum(W.ClickCount);
end;

{ v1.11.17: gui2.widgetFocusNext([reverse]) -- Tab/Shift+Tab navigation }
function Native_Gui2_WidgetFocusNext(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var Reverse: Boolean;
begin
  Result := TValue.CreateBool(False);
  Reverse := False;
  if (Args.Count >= 1) and (TValue(Args[0]).DataType = dtBoolean) then
    Reverse := TValue(Args[0]).BoolVal;
  GuiFocusNext(Reverse);
  Result := TValue.CreateBool(True);
end;

{ v1.11.17: gui2.widgetFocus(id) -- programmatic focus }
function Native_Gui2_WidgetFocus(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Idx: Integer;
  W: TGuiSDLWindow;
  Target: TGuiWidget;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 1 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Windows)) then Exit;
  Idx := GGuiSDL.Windows.IndexOf(GGuiSDL.FocusedWindowID);
  if Idx < 0 then Exit;
  W := GGuiSDL.Windows.Data[Idx];
  if not Assigned(W) then Exit;
  Target := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(Target) or not Target.Focusable then Exit;
  W.FocusedWidgetID := Target.ID;
  GuiSyncFocused(W);
  Result := TValue.CreateBool(True);
end;

{ v1.11.17: gui2.widgetGetFocused() -> focused widget id (0 if none) }
function Native_Gui2_WidgetGetFocused(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Idx: Integer;
  W: TGuiSDLWindow;
begin
  Result := TValue.CreateNum(0);
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Windows)) then Exit;
  Idx := GGuiSDL.Windows.IndexOf(GGuiSDL.FocusedWindowID);
  if Idx < 0 then Exit;
  W := GGuiSDL.Windows.Data[Idx];
  if not Assigned(W) then Exit;
  Result := TValue.CreateNum(W.FocusedWidgetID);
end;

{ v1.11.17: gui2.widgetGetKeyCount(id) -> num -- keys handled by widget }
function Native_Gui2_WidgetGetKeyCount(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateNum(0);
  if Args.Count <> 1 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  Result := TValue.CreateNum(W.KeyCount);
end;

{ v1.11.18: gui2.button(x, y, w, h, caption, [r], [g], [b]) -> widget id }
{ v1.12.1: gui2.label(x, y, w, h, text[, align[, r, g, b]]) -> id | -1 | 0 }
{ v1.12.6: gui2.scrollContainer(x, y, w, h) -> id }
function Native_Gui2_ScrollContainer(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  W: TGuiSDLWindow;
  Widget: TGuiScrollContainer;
  X, Y, WW, HH, ID: Integer;
begin
  Result := TValue.CreateNum(0);
  if Args.Count <> 4 then
  begin
    GuiSetErr('scrollContainer: expected 4 args (x, y, w, h)');
    Exit;
  end;
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Windows)) then
  begin
    GuiSetErr('scrollContainer: call gui2.init() first');
    Exit;
  end;
  X := Trunc(TValue(Args[0]).NumVal);
  Y := Trunc(TValue(Args[1]).NumVal);
  WW := Trunc(TValue(Args[2]).NumVal);
  HH := Trunc(TValue(Args[3]).NumVal);
  if not Assigned(GGuiSDL.Font) then
  begin
    GGuiSDL.LastError := 'scrollContainer: font not loaded, call gui2.setFont() first';
    Exit(TValue.CreateNum(-1));
  end;
  W := GuiCurrentWindow;
  if not Assigned(W) or not Assigned(W.Widgets) then
  begin
    GGuiSDL.LastError := 'scrollContainer: no window, call gui2.window() first';
    Exit(TValue.CreateNum(-1));
  end;
  ID := GGuiSDL.NextWidgetID;
  Inc(GGuiSDL.NextWidgetID);
  Widget := TGuiScrollContainer.Create(ID, W, X, Y, WW, HH);
  W.Widgets.Add(Widget);
  Result := TValue.CreateNum(ID);
end;

{ v1.12.6: gui2.scrollContainerAdd(containerId, childId) -> bool }
function Native_Gui2_ScrollContainerAdd(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  C, Child: TGuiWidget;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 2 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  if TValue(Args[1]).DataType <> dtNumeric then Exit;
  C := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(C) then Exit;
  if not (C is TGuiScrollContainer) then Exit;
  Child := GuiFindWidget(Trunc(TValue(Args[1]).NumVal));
  if not Assigned(Child) then Exit;
  TGuiScrollContainer(C).AddChild(Child);
  Result := TValue.CreateBool(True);
end;

{ v1.13.2: gui2.scrollContainerGetMax(id) -> {x, y} }
function Native_Gui2_ScrollContainerGetMax(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var C: TGuiWidget; D: TDictValue;
begin
  Result := TValue.CreateNull;
  if Args.Count <> 1 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  C := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(C) then Exit;
  if not (C is TGuiScrollContainer) then Exit;
  D := TDictValue.Create;
  try
    D.SetValue('x', TValue.CreateNum(TGuiScrollContainer(C).MaxScrollX));
    D.SetValue('y', TValue.CreateNum(TGuiScrollContainer(C).MaxScrollY));
    Result := TValue.CreateDict(D);
  except
    D.Free;
    raise;
  end;
end;

{ v1.13.2: gui2.scrollContainerRecompute(id) -> bool — after moving children }
function Native_Gui2_ScrollContainerRecompute(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var C: TGuiWidget;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 1 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  C := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(C) then Exit;
  if not (C is TGuiScrollContainer) then Exit;
  TGuiScrollContainer(C).RecomputeBounds;
  TGuiScrollContainer(C).ClampScroll;
  Result := TValue.CreateBool(True);
end;

{ v1.12.6: gui2.scrollContainerSetScroll(id, sx, sy) -> bool }
function Native_Gui2_ScrollContainerSetScroll(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var C: TGuiWidget;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 3 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  if TValue(Args[1]).DataType <> dtNumeric then Exit;
  if TValue(Args[2]).DataType <> dtNumeric then Exit;
  C := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(C) then Exit;
  if not (C is TGuiScrollContainer) then Exit;
  TGuiScrollContainer(C).ScrollX := Trunc(TValue(Args[1]).NumVal);
  TGuiScrollContainer(C).ScrollY := Trunc(TValue(Args[2]).NumVal);
  TGuiScrollContainer(C).ClampScroll;  { v1.13.2: clamp to children bounds }
  Result := TValue.CreateBool(True);
end;

{ v1.12.6: gui2.scrollContainerGetScroll(id) -> {x, y} }
function Native_Gui2_ScrollContainerGetScroll(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var C: TGuiWidget; D: TDictValue;
begin
  Result := TValue.CreateNull;
  if Args.Count <> 1 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  C := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(C) then Exit;
  if not (C is TGuiScrollContainer) then Exit;
  D := TDictValue.Create;
  try
    D.SetValue('x', TValue.CreateNum(TGuiScrollContainer(C).ScrollX));
    D.SetValue('y', TValue.CreateNum(TGuiScrollContainer(C).ScrollY));
    Result := TValue.CreateDict(D);
  except
    D.Free;
    raise;
  end;
end;

{ v1.12.5: gui2.scrollbar(x, y, w, h[, vertical[, contentSize, viewportSize]]) -> id }
function Native_Gui2_Scrollbar(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  W: TGuiSDLWindow;
  Widget: TGuiScrollBar;
  X, Y, WW, HH, ID, CS, VS: Integer;
  Vert: Boolean;
begin
  Result := TValue.CreateNum(0);
  if (Args.Count < 4) or (Args.Count > 7) then
  begin
    GuiSetErr('scrollbar: expected 4-7 args');
    Exit;
  end;
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Windows)) then
  begin
    GuiSetErr('scrollbar: call gui2.init() first');
    Exit;
  end;
  X := Trunc(TValue(Args[0]).NumVal);
  Y := Trunc(TValue(Args[1]).NumVal);
  WW := Trunc(TValue(Args[2]).NumVal);
  HH := Trunc(TValue(Args[3]).NumVal);
  Vert := True;
  if (Args.Count >= 5) and (TValue(Args[4]).DataType = dtBoolean) then
    Vert := TValue(Args[4]).BoolVal;
  CS := 1000; VS := 200;
  if (Args.Count >= 6) and (TValue(Args[5]).DataType = dtNumeric) then CS := Trunc(TValue(Args[5]).NumVal);
  if (Args.Count >= 7) and (TValue(Args[6]).DataType = dtNumeric) then VS := Trunc(TValue(Args[6]).NumVal);
  if not Assigned(GGuiSDL.Font) then
  begin
    GGuiSDL.LastError := 'scrollbar: font not loaded, call gui2.setFont() first';
    Exit(TValue.CreateNum(-1));
  end;
  W := GuiCurrentWindow;
  if not Assigned(W) or not Assigned(W.Widgets) then
  begin
    GGuiSDL.LastError := 'scrollbar: no window, call gui2.window() first';
    Exit(TValue.CreateNum(-1));
  end;
  ID := GGuiSDL.NextWidgetID;
  Inc(GGuiSDL.NextWidgetID);
  Widget := TGuiScrollBar.Create(ID, W, X, Y, WW, HH, Vert, CS, VS);
  W.Widgets.Add(Widget);
  Result := TValue.CreateNum(ID);
end;

{ v1.12.5: gui2.scrollbarSetRange(id, contentSize, viewportSize) -> bool }
function Native_Gui2_ScrollbarSetRange(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 3 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  if TValue(Args[1]).DataType <> dtNumeric then Exit;
  if TValue(Args[2]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiScrollBar) then Exit;
  TGuiScrollBar(W).ContentSize := Trunc(TValue(Args[1]).NumVal);
  TGuiScrollBar(W).ViewportSize := Trunc(TValue(Args[2]).NumVal);
  TGuiScrollBar(W).ClampValue;
  Result := TValue.CreateBool(True);
end;

{ v1.12.5: gui2.scrollbarSetValue(id, value) -> bool }
function Native_Gui2_ScrollbarSetValue(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 2 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  if TValue(Args[1]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiScrollBar) then Exit;
  TGuiScrollBar(W).Value := Trunc(TValue(Args[1]).NumVal);
  TGuiScrollBar(W).ClampValue;
  Result := TValue.CreateBool(True);
end;
//batas
{ v1.12.5: gui2.scrollbarGetValue(id) -> num }
function Native_Gui2_ScrollbarGetValue(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateNum(0);
  if Args.Count <> 1 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiScrollBar) then Exit;
  Result := TValue.CreateNum(TGuiScrollBar(W).Value);
end;

{ v1.12.5: gui2.scrollbarOnChange(id, fn) -> bool }
function Native_Gui2_ScrollbarOnChange(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 2 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  if TValue(Args[1]).DataType <> dtFunction then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiScrollBar) then Exit;
  if Assigned(TGuiScrollBar(W).OnChange) then TGuiScrollBar(W).OnChange.Free;
  TGuiScrollBar(W).OnChange := TValue(Args[1]).Clone;
  Result := TValue.CreateBool(True);
end;

{ v1.12.4: gui2.confirm(title, message, onYes, onNo) -> bool }
function Native_Gui2_Confirm(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Title, Message: string;
  OnYes, OnNo: TValue;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 4 then
  begin
    GuiSetErr('confirm: expected 4 args (title, message, onYes, onNo)');
    Exit;
  end;
  if not Assigned(GGuiSDL) then
  begin
    GuiSetErr('confirm: call gui2.init() first');
    Exit;
  end;
  if TValue(Args[0]).DataType <> dtString then
  begin
    GuiSetErr('confirm: title must be string');
    Exit;
  end;
  if TValue(Args[1]).DataType <> dtString then
  begin
    GuiSetErr('confirm: message must be string');
    Exit;
  end;
  OnYes := TValue(Args[2]);
  OnNo := TValue(Args[3]);
  if (not Assigned(OnYes)) or (OnYes.DataType <> dtFunction) then
  begin
    GuiSetErr('confirm: onYes must be function');
    Exit;
  end;
  if (not Assigned(OnNo)) or (OnNo.DataType <> dtFunction) then
  begin
    GuiSetErr('confirm: onNo must be function');
    Exit;
  end;
  Title := TValue(Args[0]).StrVal;
  Message := TValue(Args[1]).StrVal;
  if Assigned(GGuiSDL.ActiveAlert) then
  begin
    GGuiSDL.ActiveAlert.Free;
    GGuiSDL.ActiveAlert := nil;
  end;
  GGuiSDL.ActiveAlert := TGuiAlert.Create(Title, Message, OnYes.Clone);
  GGuiSDL.ActiveAlert.IsConfirm := True;
  GGuiSDL.ActiveAlert.OnNo := OnNo.Clone;
  Result := TValue.CreateBool(True);
end;

{ v1.12.3: gui2.alert(title, message) -> bool (v1.12.4 will add onOK callback) }
function Native_Gui2_Alert(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Title, Message: string;
begin
  Result := TValue.CreateBool(False);
  if (Args.Count < 2) or (Args.Count > 2) then
  begin
    GuiSetErr('alert: expected 2 args (title, message)');
    Exit;
  end;
  if not Assigned(GGuiSDL) then
  begin
    GuiSetErr('alert: call gui2.init() first');
    Exit;
  end;
  if TValue(Args[0]).DataType <> dtString then
  begin
    GuiSetErr('alert: title must be string');
    Exit;
  end;
  if TValue(Args[1]).DataType <> dtString then
  begin
    GuiSetErr('alert: message must be string');
    Exit;
  end;
  Title := TValue(Args[0]).StrVal;
  Message := TValue(Args[1]).StrVal;
  if Assigned(GGuiSDL.ActiveAlert) then
  begin
    GGuiSDL.ActiveAlert.Free;
    GGuiSDL.ActiveAlert := nil;
  end;
  GGuiSDL.ActiveAlert := TGuiAlert.Create(Title, Message, nil);
  Result := TValue.CreateBool(True);
end;

{ v1.12.2: gui2.progressBar(x, y, w, h[, initial[, bgR,g,b[, fgR,g,b]]]) -> id | -1 | 0 }
function Native_Gui2_ProgressBar(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  W: TGuiSDLWindow;
  Widget: TGuiProgressBar;
  X, Y, WW, HH, ID, InitVal: Integer;
  BR, BG, BB, FR, FG, FB: Integer;
  Vertical: Boolean;
begin
  Result := TValue.CreateNum(0);
  if (Args.Count < 4) or (Args.Count > 12) then
  begin
    GuiSetErr('progressBar: expected 4-12 args');
    Exit;
  end;
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Windows)) then
  begin
    GuiSetErr('progressBar: call gui2.init() first');
    Exit;
  end;
  X := Trunc(TValue(Args[0]).NumVal);
  Y := Trunc(TValue(Args[1]).NumVal);
  WW := Trunc(TValue(Args[2]).NumVal);
  HH := Trunc(TValue(Args[3]).NumVal);
  InitVal := 0;
  if (Args.Count >= 5) and (TValue(Args[4]).DataType = dtNumeric) then InitVal := Trunc(TValue(Args[4]).NumVal);
  Vertical := False;
  if (Args.Count >= 6) and (TValue(Args[5]).DataType = dtBoolean) then Vertical := TValue(Args[5]).BoolVal;
  BR := 40; BG := 40; BB := 60;
  FR := 80; FG := 160; FB := 240;
  if (Args.Count >= 9) and (TValue(Args[6]).DataType = dtNumeric) then BR := Trunc(TValue(Args[6]).NumVal);
  if (Args.Count >= 9) and (TValue(Args[7]).DataType = dtNumeric) then BG := Trunc(TValue(Args[7]).NumVal);
  if (Args.Count >= 9) and (TValue(Args[8]).DataType = dtNumeric) then BB := Trunc(TValue(Args[8]).NumVal);
  if (Args.Count >= 12) and (TValue(Args[9]).DataType = dtNumeric) then FR := Trunc(TValue(Args[9]).NumVal);
  if (Args.Count >= 12) and (TValue(Args[10]).DataType = dtNumeric) then FG := Trunc(TValue(Args[10]).NumVal);
  if (Args.Count >= 12) and (TValue(Args[11]).DataType = dtNumeric) then FB := Trunc(TValue(Args[11]).NumVal);
  if not Assigned(GGuiSDL.Font) then
  begin
    GGuiSDL.LastError := 'progressBar: font not loaded, call gui2.setFont() first';
    Exit(TValue.CreateNum(-1));
  end;
  W := GuiCurrentWindow;
  if not Assigned(W) or not Assigned(W.Widgets) then
  begin
    GGuiSDL.LastError := 'progressBar: no window, call gui2.window() first';
    Exit(TValue.CreateNum(-1));
  end;
  ID := GGuiSDL.NextWidgetID;
  Inc(GGuiSDL.NextWidgetID);
  Widget := TGuiProgressBar.Create(ID, W, X, Y, WW, HH, InitVal);
  Widget.Vertical := Vertical;
  Widget.BgR := UInt8(BR); Widget.BgG := UInt8(BG); Widget.BgB := UInt8(BB);
  Widget.FgR := UInt8(FR); Widget.FgG := UInt8(FG); Widget.FgB := UInt8(FB);
  W.Widgets.Add(Widget);
  Result := TValue.CreateNum(ID);
end;

{ v1.12.2: gui2.progressSetValue(id, value) -> bool }
function Native_Gui2_ProgressSetValue(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget; V: Integer;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 2 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  if TValue(Args[1]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiProgressBar) then Exit;
  V := Trunc(TValue(Args[1]).NumVal);
  if V < 0 then V := 0;
  if V > 100 then V := 100;
  TGuiProgressBar(W).Value := V;
  Result := TValue.CreateBool(True);
end;

{ v1.12.2: gui2.progressGetValue(id) -> num }
function Native_Gui2_ProgressGetValue(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateNum(0);
  if Args.Count <> 1 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiProgressBar) then Exit;
  Result := TValue.CreateNum(TGuiProgressBar(W).Value);
end;

function Native_Gui2_Label(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  W: TGuiSDLWindow;
  Widget: TGuiLabel;
  X, Y, WW, HH, ID: Integer;
  R, G, B: Integer;
  Caption: string;
  Align: Integer;
begin
  Result := TValue.CreateNum(0);
  if (Args.Count < 5) or (Args.Count > 9) then
  begin
    GuiSetErr('label: expected 5-9 args');
    Exit;
  end;
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Windows)) then
  begin
    GuiSetErr('label: call gui2.init() first');
    Exit;
  end;
  if TValue(Args[4]).DataType <> dtString then
  begin
    GuiSetErr('label: caption must be string');
    Exit(TValue.CreateNum(-1));
  end;
  X := Trunc(TValue(Args[0]).NumVal);
  Y := Trunc(TValue(Args[1]).NumVal);
  WW := Trunc(TValue(Args[2]).NumVal);
  HH := Trunc(TValue(Args[3]).NumVal);
  Caption := TValue(Args[4]).StrVal;
  Align := 0;
  if (Args.Count >= 6) and (TValue(Args[5]).DataType = dtNumeric) then
    Align := Trunc(TValue(Args[5]).NumVal);
  R := 0; G := 0; B := 0;
  if (Args.Count >= 7) and (TValue(Args[6]).DataType = dtNumeric) then R := Trunc(TValue(Args[6]).NumVal);
  if (Args.Count >= 8) and (TValue(Args[7]).DataType = dtNumeric) then G := Trunc(TValue(Args[7]).NumVal);
  if (Args.Count >= 9) and (TValue(Args[8]).DataType = dtNumeric) then B := Trunc(TValue(Args[8]).NumVal);
  if not Assigned(GGuiSDL.Font) then
  begin
    GGuiSDL.LastError := 'label: font not loaded, call gui2.setFont() first';
    Exit(TValue.CreateNum(-1));
  end;
  W := GuiCurrentWindow;
  if not Assigned(W) or not Assigned(W.Widgets) then
  begin
    GGuiSDL.LastError := 'label: no window, call gui2.window() first';
    Exit(TValue.CreateNum(-1));
  end;
  ID := GGuiSDL.NextWidgetID;
  Inc(GGuiSDL.NextWidgetID);
  Widget := TGuiLabel.Create(ID, W, X, Y, WW, HH, Caption, Align);
  if (R > 0) or (G > 0) or (B > 0) then
  begin
    Widget.BgR := UInt8(R); Widget.BgG := UInt8(G); Widget.BgB := UInt8(B);
  end;
  W.Widgets.Add(Widget);
  Result := TValue.CreateNum(ID);
end;

{ v1.12.1: gui2.labelGetText(id) -> str }
function Native_Gui2_LabelGetText(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateStr('');
  if Args.Count <> 1 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiLabel) then Exit;
  Result := TValue.CreateStr(TGuiLabel(W).Caption);
end;

{ v1.12.1: gui2.labelSetText(id, text) -> bool }
function Native_Gui2_LabelSetText(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 2 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  if TValue(Args[1]).DataType <> dtString then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiLabel) then Exit;
  TGuiLabel(W).Caption := TValue(Args[1]).StrVal;
  Result := TValue.CreateBool(True);
end;

{ v1.12.1: gui2.labelSetColor(id, r, g, b) -> bool }
function Native_Gui2_LabelSetColor(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 4 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  if TValue(Args[1]).DataType <> dtNumeric then Exit;
  if TValue(Args[2]).DataType <> dtNumeric then Exit;
  if TValue(Args[3]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiLabel) then Exit;
  TGuiLabel(W).BgR := UInt8(Trunc(TValue(Args[1]).NumVal));
  TGuiLabel(W).BgG := UInt8(Trunc(TValue(Args[2]).NumVal));
  TGuiLabel(W).BgB := UInt8(Trunc(TValue(Args[3]).NumVal));
  Result := TValue.CreateBool(True);
end;

function Native_Gui2_Button(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  W: TGuiSDLWindow;
  Widget: TGuiButton;
  X, Y, WW, HH, ID: Integer;
  R, G, B: Integer;
  Caption: string;
begin
  Result := TValue.CreateNum(0);
  if (Args.Count < 5) or (Args.Count > 8) then begin GuiSetErr('button: expected 5-8 args'); Exit; end;
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Windows)) then begin GuiSetErr('button: call gui2.init() first'); Exit; end;
  if TValue(Args[4]).DataType <> dtString then begin GuiSetErr('button: caption must be string'); Exit(TValue.CreateNum(-1)); end;
  X := Trunc(TValue(Args[0]).NumVal);
  Y := Trunc(TValue(Args[1]).NumVal);
  WW := Trunc(TValue(Args[2]).NumVal);
  HH := Trunc(TValue(Args[3]).NumVal);
  Caption := TValue(Args[4]).StrVal;
  R := 80; G := 120; B := 200;
  if (Args.Count >= 6) and (TValue(Args[5]).DataType = dtNumeric) then R := Trunc(TValue(Args[5]).NumVal);
  if (Args.Count >= 7) and (TValue(Args[6]).DataType = dtNumeric) then G := Trunc(TValue(Args[6]).NumVal);
  if (Args.Count >= 8) and (TValue(Args[7]).DataType = dtNumeric) then B := Trunc(TValue(Args[7]).NumVal);
  if not Assigned(GGuiSDL.Font) then
  begin
    GGuiSDL.LastError := 'button: font not loaded, call gui2.setFont() first';
    Exit(TValue.CreateNum(-1));
  end;
  W := GuiCurrentWindow;
  if not Assigned(W) or not Assigned(W.Widgets) then begin GGuiSDL.LastError := 'button: no window, call gui2.window() first'; Exit(TValue.CreateNum(-1)); end;
  ID := GGuiSDL.NextWidgetID;
  Inc(GGuiSDL.NextWidgetID);
  Widget := TGuiButton.Create(ID, W,
    X, Y, WW, HH, Caption, UInt8(R), UInt8(G), UInt8(B));
  W.Widgets.Add(Widget);
  Result := TValue.CreateNum(ID);
end;

{ v1.11.18: gui2.buttonSetCaption(id, str) -> bool }
function Native_Gui2_ButtonSetCaption(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 2 then Exit;
  if (TValue(Args[0]).DataType <> dtNumeric) then Exit;
  if (TValue(Args[1]).DataType <> dtString) then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiButton) then Exit;
  TGuiButton(W).Caption := TValue(Args[1]).StrVal;
  Result := TValue.CreateBool(True);
end;

{ v1.11.18: gui2.buttonGetCaption(id) -> str or '' }
function Native_Gui2_ButtonGetCaption(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateStr('');
  if Args.Count <> 1 then Exit;
  if (TValue(Args[0]).DataType <> dtNumeric) then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiButton) then Exit;
  Result := TValue.CreateStr(TGuiButton(W).Caption);
end;

{ v1.11.20: invoke user callback via mini-VM (0 args, exceptions swallowed) }
procedure GuiInvokeCallback(Cb: TValue; CallEnv: TSymbolTable);
var
  MiniVM: TVM;
  TmpChunk: TChunk;
  Res: TValue;
begin
  if (not Assigned(Cb)) or (Cb.DataType <> dtFunction) then Exit;
  MiniVM := nil;
  TmpChunk := nil;
  try
    try
      if Assigned(Cb.ClosureEnv) then
        MiniVM := TVM.Create(Cb.ClosureEnv)
      else if Assigned(CallEnv) then
        MiniVM := TVM.Create(CallEnv.GetGlobal)
      else
        MiniVM := TVM.Create(nil);
      TmpChunk := TChunk.Create;
      TmpChunk.AddInstruction(opcConstant, TmpChunk.AddConstant(Cb.Clone));
      TmpChunk.AddInstruction(opcCall, 0);
      TmpChunk.AddInstruction(opcReturn);
      Res := MiniVM.Run(TmpChunk);
      if Assigned(Res) then Res.Free;
    except
      { v1.11.20: swallow callback errors -- must not crash GUI loop }
    end;
  finally
    if Assigned(TmpChunk) then TmpChunk.Free;
    if Assigned(MiniVM) then MiniVM.Free;
  end;
end;

{ v1.11.20: gui2.buttonOnClick(id, fn) -> bool }
function Native_Gui2_ButtonOnClick(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 2 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  if TValue(Args[1]).DataType <> dtFunction then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiButton) then Exit;
  if Assigned(TGuiButton(W).OnClick) then TGuiButton(W).OnClick.Free;
  TGuiButton(W).OnClick := TValue(Args[1]).Clone;
  Result := TValue.CreateBool(True);
end;

{ v1.11.20: gui2.buttonClearOnClick(id) -> bool }
function Native_Gui2_ButtonClearOnClick(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 1 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiButton) then Exit;
  if Assigned(TGuiButton(W).OnClick) then
  begin
    TGuiButton(W).OnClick.Free;
    TGuiButton(W).OnClick := nil;
  end;
  Result := TValue.CreateBool(True);
end;

{ v1.11.21: gui2.edit(x, y, w, [initial], [r], [g], [b]) -> widget id }
function Native_Gui2_Edit(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  W: TGuiSDLWindow;
  Widget: TGuiEdit;
  X, Y, WW, ID: Integer;
  R, G, B: Integer;
  Initial: string;
begin
  Result := TValue.CreateNum(0);
  if (Args.Count < 3) or (Args.Count > 7) then begin GuiSetErr('edit: expected 3-7 args'); Exit; end;
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Windows)) then begin GuiSetErr('edit: call gui2.init() first'); Exit; end;
  X := Trunc(TValue(Args[0]).NumVal);
  Y := Trunc(TValue(Args[1]).NumVal);
  WW := Trunc(TValue(Args[2]).NumVal);
  Initial := '';
  if (Args.Count >= 4) and (TValue(Args[3]).DataType = dtString) then
    Initial := TValue(Args[3]).StrVal;
  R := 40; G := 40; B := 40;
  if (Args.Count >= 5) and (TValue(Args[4]).DataType = dtNumeric) then R := Trunc(TValue(Args[4]).NumVal);
  if (Args.Count >= 6) and (TValue(Args[5]).DataType = dtNumeric) then G := Trunc(TValue(Args[5]).NumVal);
  if (Args.Count >= 7) and (TValue(Args[6]).DataType = dtNumeric) then B := Trunc(TValue(Args[6]).NumVal);
  if not Assigned(GGuiSDL.Font) then
  begin
    GGuiSDL.LastError := 'edit: font not loaded, call gui2.setFont() first';
    Exit(TValue.CreateNum(-1));
  end;
  W := GuiCurrentWindow;
  if not Assigned(W) or not Assigned(W.Widgets) then begin GGuiSDL.LastError := 'edit: no window, call gui2.window() first'; Exit(TValue.CreateNum(-1)); end;
  ID := GGuiSDL.NextWidgetID;
  Inc(GGuiSDL.NextWidgetID);
  Widget := TGuiEdit.Create(ID, W, X, Y, WW, Initial, UInt8(R), UInt8(G), UInt8(B));
  W.Widgets.Add(Widget);
  Result := TValue.CreateNum(ID);
end;

{ v1.11.21: gui2.editGetText(id) -> str }
function Native_Gui2_EditGetText(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateStr('');
  if Args.Count <> 1 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiEdit) then Exit;
  Result := TValue.CreateStr(TGuiEdit(W).EditText);
end;

{ v1.11.21: gui2.editSetText(id, str) -> bool -- cursor at end }
function Native_Gui2_EditSetText(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 2 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  if TValue(Args[1]).DataType <> dtString then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiEdit) then Exit;
  TGuiEdit(W).EditText := TValue(Args[1]).StrVal;
  TGuiEdit(W).CursorPos := Length(TGuiEdit(W).EditText);
  Result := TValue.CreateBool(True);
end;

{ v1.11.25: gui2.editGetSelection(id) -> {start, end} or {start: -1} }
function Native_Gui2_EditGetSelection(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget; D: TDictValue;
begin
  Result := TValue.CreateNull;
  if Args.Count <> 1 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiEdit) then Exit;
  D := TDictValue.Create;
  try
    if GuiEditHasSelection(TGuiEdit(W)) then
    begin
      D.SetValue('start', TValue.CreateNum(GuiEditSelStart(TGuiEdit(W))));
      D.SetValue('finish', TValue.CreateNum(GuiEditSelEnd(TGuiEdit(W))));
    end
    else
    begin
      D.SetValue('start', TValue.CreateNum(-1));
      D.SetValue('finish', TValue.CreateNum(-1));
    end;
    Result := TValue.CreateDict(D);
  except
    D.Free;
    raise;
  end;
end;

{ v1.11.27: gui2.memo(x, y, w, h, [initial], [r], [g], [b]) -> widget id }
function Native_Gui2_Memo(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  W: TGuiSDLWindow;
  Widget: TGuiMemo;
  X, Y, WW, HH, ID: Integer;
  R, G, B: Integer;
  Initial: string;
begin
  Result := TValue.CreateNum(0);
  if (Args.Count < 4) or (Args.Count > 8) then begin GuiSetErr('memo: expected 4-8 args'); Exit; end;
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Windows)) then begin GuiSetErr('memo: call gui2.init() first'); Exit; end;
  X := Trunc(TValue(Args[0]).NumVal);
  Y := Trunc(TValue(Args[1]).NumVal);
  WW := Trunc(TValue(Args[2]).NumVal);
  HH := Trunc(TValue(Args[3]).NumVal);
  Initial := '';
  if (Args.Count >= 5) and (TValue(Args[4]).DataType = dtString) then
    Initial := TValue(Args[4]).StrVal;
  R := 40; G := 40; B := 40;
  if (Args.Count >= 6) and (TValue(Args[5]).DataType = dtNumeric) then R := Trunc(TValue(Args[5]).NumVal);
  if (Args.Count >= 7) and (TValue(Args[6]).DataType = dtNumeric) then G := Trunc(TValue(Args[6]).NumVal);
  if (Args.Count >= 8) and (TValue(Args[7]).DataType = dtNumeric) then B := Trunc(TValue(Args[7]).NumVal);
  if not Assigned(GGuiSDL.Font) then
  begin
    GGuiSDL.LastError := 'memo: font not loaded, call gui2.setFont() first';
    Exit(TValue.CreateNum(-1));
  end;
  W := GuiCurrentWindow;
  if not Assigned(W) or not Assigned(W.Widgets) then begin GGuiSDL.LastError := 'memo: no window, call gui2.window() first'; Exit(TValue.CreateNum(-1)); end;
  ID := GGuiSDL.NextWidgetID;
  Inc(GGuiSDL.NextWidgetID);
  Widget := TGuiMemo.Create(ID, W, X, Y, WW, HH, Initial, UInt8(R), UInt8(G), UInt8(B));
  W.Widgets.Add(Widget);
  Result := TValue.CreateNum(ID);
end;

{ v1.11.27: gui2.memoGetText(id) -> str (lines joined by \n) }
function Native_Gui2_MemoGetText(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateStr('');
  if Args.Count <> 1 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiMemo) then Exit;
  Result := TValue.CreateStr(TGuiMemo(W).JoinToText);
end;

{ v1.11.27: gui2.memoSetText(id, str) -> bool -- cursor to end }
function Native_Gui2_MemoSetText(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 2 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  if TValue(Args[1]).DataType <> dtString then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiMemo) then Exit;
  TGuiMemo(W).SplitFromText(TValue(Args[1]).StrVal);
  TGuiMemo(W).CursorLine := TGuiMemo(W).Lines.Count - 1;
  TGuiMemo(W).CursorCol := Length(TGuiMemo(W).Lines[TGuiMemo(W).CursorLine]);
  TGuiMemo(W).ScrollTop := 0;
  TGuiMemo(W).EnsureCursorVisible;
  Result := TValue.CreateBool(True);
end;

{ v1.11.27: gui2.memoGetCursor(id) -> {line, col} }
function Native_Gui2_MemoGetCursor(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget; D: TDictValue;
begin
  Result := TValue.CreateNull;
  if Args.Count <> 1 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiMemo) then Exit;
  D := TDictValue.Create;
  try
    D.SetValue('line', TValue.CreateNum(TGuiMemo(W).CursorLine));
    D.SetValue('col', TValue.CreateNum(TGuiMemo(W).CursorCol));
    Result := TValue.CreateDict(D);
  except
    D.Free;
    raise;
  end;
end;

{ v1.11.28: gui2.memoGetSelection(id) -> {start_line, start_col, end_line, end_col} or {-1}* }
function Native_Gui2_MemoGetSelection(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget; D: TDictValue; SLine, SCol, ELine, ECol: Integer;
begin
  Result := TValue.CreateNull;
  if Args.Count <> 1 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiMemo) then Exit;
  D := TDictValue.Create;
  try
    if MemoHasSelection(TGuiMemo(W)) then
    begin
      MemoSelRange(TGuiMemo(W), SLine, SCol, ELine, ECol);
      D.SetValue('start_line', TValue.CreateNum(SLine));
      D.SetValue('start_col', TValue.CreateNum(SCol));
      D.SetValue('end_line', TValue.CreateNum(ELine));
      D.SetValue('end_col', TValue.CreateNum(ECol));
    end
    else
    begin
      D.SetValue('start_line', TValue.CreateNum(-1));
      D.SetValue('start_col', TValue.CreateNum(-1));
      D.SetValue('end_line', TValue.CreateNum(-1));
      D.SetValue('end_col', TValue.CreateNum(-1));
    end;
    Result := TValue.CreateDict(D);
  except
    D.Free;
    raise;
  end;
end;

{ v1.11.29: gui2.memoSetScrollTop(id, n) -> bool }
function Native_Gui2_MemoSetScrollTop(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget; N: Integer;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 2 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  if TValue(Args[1]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiMemo) then Exit;
  N := Trunc(TValue(Args[1]).NumVal);
  if N < 0 then N := 0;
  if N >= TGuiMemo(W).Lines.Count then
    N := TGuiMemo(W).Lines.Count - TGuiMemo(W).VisibleLineCount;
  if N < 0 then N := 0;
  TGuiMemo(W).ScrollTop := N;
  Result := TValue.CreateBool(True);
end;

{ v1.11.29: gui2.memoGetScrollTop(id) -> num }
function Native_Gui2_MemoGetScrollTop(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateNum(0);
  if Args.Count <> 1 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiMemo) then Exit;
  Result := TValue.CreateNum(TGuiMemo(W).ScrollTop);
end;

{ v1.11.30: gui2.memoSetSpacing(id, line_spacing, pad_top, pad_bottom, pad_left) -> bool }
function Native_Gui2_MemoSetSpacing(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 5 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiMemo) then Exit;
  if TValue(Args[1]).DataType = dtNumeric then
    TGuiMemo(W).LineSpacing := Trunc(TValue(Args[1]).NumVal);
  if TValue(Args[2]).DataType = dtNumeric then
    TGuiMemo(W).PadTop := Trunc(TValue(Args[2]).NumVal);
  if TValue(Args[3]).DataType = dtNumeric then
    TGuiMemo(W).PadBottom := Trunc(TValue(Args[3]).NumVal);
  if TValue(Args[4]).DataType = dtNumeric then
    TGuiMemo(W).PadLeft := Trunc(TValue(Args[4]).NumVal);
  { recompute LineHeight if FontHeight known }
  if TGuiMemo(W).FontHeight > 0 then
    TGuiMemo(W).LineHeight := TGuiMemo(W).FontHeight + TGuiMemo(W).LineSpacing;
  Result := TValue.CreateBool(True);
end;

{ v1.11.30: gui2.memoGetSpacing(id) -> {line_spacing, pad_top, pad_bottom, pad_left} }
function Native_Gui2_MemoGetSpacing(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget; D: TDictValue;
begin
  Result := TValue.CreateNull;
  if Args.Count <> 1 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiMemo) then Exit;
  D := TDictValue.Create;
  try
    D.SetValue('line_spacing', TValue.CreateNum(TGuiMemo(W).LineSpacing));
    D.SetValue('pad_top', TValue.CreateNum(TGuiMemo(W).PadTop));
    D.SetValue('pad_bottom', TValue.CreateNum(TGuiMemo(W).PadBottom));
    D.SetValue('pad_left', TValue.CreateNum(TGuiMemo(W).PadLeft));
    Result := TValue.CreateDict(D);
  except
    D.Free;
    raise;
  end;
end;

{ v1.11.31: gui2.memoSetWrap(id, enabled) -> bool }
function Native_Gui2_MemoSetWrap(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 2 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  if TValue(Args[1]).DataType <> dtBoolean then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiMemo) then Exit;
  TGuiMemo(W).WrapEnabled := TValue(Args[1]).BoolVal;
  Result := TValue.CreateBool(True);
end;

{ v1.11.31: gui2.memoGetWrap(id) -> bool }
function Native_Gui2_MemoGetWrap(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 1 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiMemo) then Exit;
  Result := TValue.CreateBool(TGuiMemo(W).WrapEnabled);
end;

{ v1.11.31: gui2.memoGetVisualLineCount(id) -> num (debug) }
function Native_Gui2_MemoGetVisualLineCount(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateNum(0);
  if Args.Count <> 1 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiMemo) then Exit;
  Result := TValue.CreateNum(TGuiMemo(W).VisualLineCount);
end;

{ v1.11.32: gui2.memoSetLineNumbers(id, enabled) -> bool }
function Native_Gui2_MemoSetLineNumbers(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 2 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  if TValue(Args[1]).DataType <> dtBoolean then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiMemo) then Exit;
  TGuiMemo(W).LineNumbersEnabled := TValue(Args[1]).BoolVal;
  Result := TValue.CreateBool(True);
end;

{ v1.11.32: gui2.memoGetLineNumbers(id) -> bool }
function Native_Gui2_MemoGetLineNumbers(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 1 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiMemo) then Exit;
  Result := TValue.CreateBool(TGuiMemo(W).LineNumbersEnabled);
end;

{ v1.11.33: gui2.combobox(x, y, w, [initial], [r], [g], [b]) -> id }
function Native_Gui2_Combobox(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  W: TGuiSDLWindow;
  Widget: TGuiComboBox;
  X, Y, WW, ID: Integer;
  R, G, B: Integer;
  Initial: string;
begin
  Result := TValue.CreateNum(0);
  if (Args.Count < 3) or (Args.Count > 7) then begin GuiSetErr('combobox: expected 3-7 args'); Exit; end;
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Windows)) then begin GuiSetErr('combobox: call gui2.init() first'); Exit; end;
  X := Trunc(TValue(Args[0]).NumVal);
  Y := Trunc(TValue(Args[1]).NumVal);
  WW := Trunc(TValue(Args[2]).NumVal);
  Initial := '';
  if (Args.Count >= 4) and (TValue(Args[3]).DataType = dtString) then
    Initial := TValue(Args[3]).StrVal;
  R := 40; G := 40; B := 60;
  if (Args.Count >= 5) and (TValue(Args[4]).DataType = dtNumeric) then R := Trunc(TValue(Args[4]).NumVal);
  if (Args.Count >= 6) and (TValue(Args[5]).DataType = dtNumeric) then G := Trunc(TValue(Args[5]).NumVal);
  if (Args.Count >= 7) and (TValue(Args[6]).DataType = dtNumeric) then B := Trunc(TValue(Args[6]).NumVal);
  if not Assigned(GGuiSDL.Font) then
  begin
    GGuiSDL.LastError := 'combobox: font not loaded, call gui2.setFont() first';
    Exit(TValue.CreateNum(-1));
  end;
  W := GuiCurrentWindow;
  if not Assigned(W) or not Assigned(W.Widgets) then begin GGuiSDL.LastError := 'combobox: no window, call gui2.window() first'; Exit(TValue.CreateNum(-1)); end;
  ID := GGuiSDL.NextWidgetID;
  Inc(GGuiSDL.NextWidgetID);
  Widget := TGuiComboBox.Create(ID, W, X, Y, WW, Initial, UInt8(R), UInt8(G), UInt8(B));
  W.Widgets.Add(Widget);
  Result := TValue.CreateNum(ID);
end;

{ v1.11.33: gui2.comboSetItems(id, arr) -> bool }
function Native_Gui2_ComboSetItems(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget; I: Integer;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 2 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  if TValue(Args[1]).DataType <> dtArray then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiComboBox) then Exit;
  TGuiComboBox(W).Items.Clear;
  for I := 0 to TValue(Args[1]).ArrayVal.Count - 1 do
    if Assigned(TValue(Args[1]).ArrayVal[I]) and
       (TValue(Args[1]).ArrayVal[I].DataType = dtString) then
      TGuiComboBox(W).Items.Add(TValue(Args[1]).ArrayVal[I].StrVal);
  if TGuiComboBox(W).SelectedIdx >= TGuiComboBox(W).Items.Count then
    TGuiComboBox(W).SelectedIdx := TGuiComboBox(W).Items.Count - 1;
  if (TGuiComboBox(W).SelectedIdx < 0) and (TGuiComboBox(W).Items.Count > 0) then
    TGuiComboBox(W).SelectedIdx := 0;
  Result := TValue.CreateBool(True);
end;

{ v1.11.33: gui2.comboGetItems(id) -> arr }
function Native_Gui2_ComboGetItems(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget; L: TValueList; I: Integer;
begin
  Result := TValue.CreateNull;
  if Args.Count <> 1 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiComboBox) then Exit;
  L := TValueList.Create(True);
  try
    for I := 0 to TGuiComboBox(W).Items.Count - 1 do
      L.Add(TValue.CreateStr(TGuiComboBox(W).Items[I]));
    Result := TValue.CreateArray(L);
  except
    L.Free;
    raise;
  end;
end;

{ v1.11.33: gui2.comboGetSelected(id) -> num (-1 if none) }
function Native_Gui2_ComboGetSelected(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateNum(-1);
  if Args.Count <> 1 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiComboBox) then Exit;
  Result := TValue.CreateNum(TGuiComboBox(W).SelectedIdx);
end;

{ v1.11.33: gui2.comboSetSelected(id, n) -> bool }
function Native_Gui2_ComboSetSelected(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget; N: Integer;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 2 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  if TValue(Args[1]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiComboBox) then Exit;
  N := Trunc(TValue(Args[1]).NumVal);
  if N < -1 then N := -1;
  if N >= TGuiComboBox(W).Items.Count then N := TGuiComboBox(W).Items.Count - 1;
  TGuiComboBox(W).SelectedIdx := N;
  Result := TValue.CreateBool(True);
end;

{ v1.11.33: gui2.comboGetSelectedText(id) -> str }
function Native_Gui2_ComboGetSelectedText(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateStr('');
  if Args.Count <> 1 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiComboBox) then Exit;
  Result := TValue.CreateStr(TGuiComboBox(W).SelectedText);
end;

{ v1.11.33: gui2.comboIsOpen(id) -> bool }
function Native_Gui2_ComboIsOpen(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 1 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiComboBox) then Exit;
  Result := TValue.CreateBool(TGuiComboBox(W).DropdownOpen);
end;

{ v1.11.34: gui2.listbox(x, y, w, h, [initial], [r], [g], [b]) -> id }
function Native_Gui2_ListBox(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  W: TGuiSDLWindow;
  Widget: TGuiListBox;
  X, Y, WW, HH, ID: Integer;
  R, G, B: Integer;
  Initial: string;
begin
  Result := TValue.CreateNum(0);
  if (Args.Count < 4) or (Args.Count > 8) then begin GuiSetErr('listbox: expected 4-8 args'); Exit; end;
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Windows)) then begin GuiSetErr('listbox: call gui2.init() first'); Exit; end;
  X := Trunc(TValue(Args[0]).NumVal);
  Y := Trunc(TValue(Args[1]).NumVal);
  WW := Trunc(TValue(Args[2]).NumVal);
  HH := Trunc(TValue(Args[3]).NumVal);
  Initial := '';
  if (Args.Count >= 5) and (TValue(Args[4]).DataType = dtString) then
    Initial := TValue(Args[4]).StrVal;
  R := 40; G := 40; B := 60;
  if (Args.Count >= 6) and (TValue(Args[5]).DataType = dtNumeric) then R := Trunc(TValue(Args[5]).NumVal);
  if (Args.Count >= 7) and (TValue(Args[6]).DataType = dtNumeric) then G := Trunc(TValue(Args[6]).NumVal);
  if (Args.Count >= 8) and (TValue(Args[7]).DataType = dtNumeric) then B := Trunc(TValue(Args[7]).NumVal);
  if not Assigned(GGuiSDL.Font) then
  begin
    GGuiSDL.LastError := 'listbox: font not loaded, call gui2.setFont() first';
    Exit(TValue.CreateNum(-1));
  end;
  W := GuiCurrentWindow;
  if not Assigned(W) or not Assigned(W.Widgets) then begin GGuiSDL.LastError := 'listbox: no window, call gui2.window() first'; Exit(TValue.CreateNum(-1)); end;
  ID := GGuiSDL.NextWidgetID;
  Inc(GGuiSDL.NextWidgetID);
  Widget := TGuiListBox.Create(ID, W, X, Y, WW, HH, Initial, UInt8(R), UInt8(G), UInt8(B));
  W.Widgets.Add(Widget);
  Result := TValue.CreateNum(ID);
end;

{ v1.11.34: gui2.listSetItems(id, arr) -> bool }
function Native_Gui2_ListSetItems(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget; I: Integer;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 2 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  if TValue(Args[1]).DataType <> dtArray then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiListBox) then Exit;
  TGuiListBox(W).Items.Clear;
  for I := 0 to TValue(Args[1]).ArrayVal.Count - 1 do
    if Assigned(TValue(Args[1]).ArrayVal[I]) and
       (TValue(Args[1]).ArrayVal[I].DataType = dtString) then
      TGuiListBox(W).Items.Add(TValue(Args[1]).ArrayVal[I].StrVal);
  if TGuiListBox(W).SelectedIdx >= TGuiListBox(W).Items.Count then
    TGuiListBox(W).SelectedIdx := TGuiListBox(W).Items.Count - 1;
  Result := TValue.CreateBool(True);
end;

{ v1.11.34: gui2.listGetItems(id) -> arr }
function Native_Gui2_ListGetItems(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget; L: TValueList; I: Integer;
begin
  Result := TValue.CreateNull;
  if Args.Count <> 1 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiListBox) then Exit;
  L := TValueList.Create(True);
  try
    for I := 0 to TGuiListBox(W).Items.Count - 1 do
      L.Add(TValue.CreateStr(TGuiListBox(W).Items[I]));
    Result := TValue.CreateArray(L);
  except
    L.Free;
    raise;
  end;
end;

{ v1.11.34: gui2.listGetSelected(id) -> num (-1 if none) }
function Native_Gui2_ListGetSelected(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateNum(-1);
  if Args.Count <> 1 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiListBox) then Exit;
  Result := TValue.CreateNum(TGuiListBox(W).SelectedIdx);
end;

{ v1.11.34: gui2.listSetSelected(id, n) -> bool }
function Native_Gui2_ListSetSelected(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget; N: Integer;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 2 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  if TValue(Args[1]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiListBox) then Exit;
  N := Trunc(TValue(Args[1]).NumVal);
  if N < -1 then N := -1;
  if N >= TGuiListBox(W).Items.Count then N := TGuiListBox(W).Items.Count - 1;
  TGuiListBox(W).SelectedIdx := N;
  TGuiListBox(W).EnsureSelectedVisible;
  Result := TValue.CreateBool(True);
end;

{ v1.11.34: gui2.listGetSelectedText(id) -> str }
function Native_Gui2_ListGetSelectedText(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateStr('');
  if Args.Count <> 1 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiListBox) then Exit;
  Result := TValue.CreateStr(TGuiListBox(W).SelectedText);
end;

{ v1.11.35: gui2.checkbox(x, y, caption, [checked], [r], [g], [b]) -> id }
function Native_Gui2_Checkbox(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  W: TGuiSDLWindow;
  Widget: TGuiCheckbox;
  X, Y, ID: Integer;
  R, G, B: Integer;
  Caption: string;
  Checked: Boolean;
begin
  Result := TValue.CreateNum(0);
  if (Args.Count < 3) or (Args.Count > 7) then begin GuiSetErr('checkbox: expected 3-7 args'); Exit; end;
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Windows)) then begin GuiSetErr('checkbox: call gui2.init() first'); Exit; end;
  if TValue(Args[2]).DataType <> dtString then begin GuiSetErr('checkbox: caption must be string'); Exit(TValue.CreateNum(-1)); end;
  X := Trunc(TValue(Args[0]).NumVal);
  Y := Trunc(TValue(Args[1]).NumVal);
  Caption := TValue(Args[2]).StrVal;
  Checked := False;
  if (Args.Count >= 4) and (TValue(Args[3]).DataType = dtBoolean) then
    Checked := TValue(Args[3]).BoolVal;
  R := 40; G := 40; B := 60;
  if (Args.Count >= 5) and (TValue(Args[4]).DataType = dtNumeric) then R := Trunc(TValue(Args[4]).NumVal);
  if (Args.Count >= 6) and (TValue(Args[5]).DataType = dtNumeric) then G := Trunc(TValue(Args[5]).NumVal);
  if (Args.Count >= 7) and (TValue(Args[6]).DataType = dtNumeric) then B := Trunc(TValue(Args[6]).NumVal);
  if not Assigned(GGuiSDL.Font) then
  begin
    GGuiSDL.LastError := 'checkbox: font not loaded, call gui2.setFont() first';
    Exit(TValue.CreateNum(-1));
  end;
  W := GuiCurrentWindow;
  if not Assigned(W) or not Assigned(W.Widgets) then begin GGuiSDL.LastError := 'checkbox: no window, call gui2.window() first'; Exit(TValue.CreateNum(-1)); end;
  ID := GGuiSDL.NextWidgetID;
  Inc(GGuiSDL.NextWidgetID);
  Widget := TGuiCheckbox.Create(ID, W, X, Y, Caption, Checked, UInt8(R), UInt8(G), UInt8(B));
  W.Widgets.Add(Widget);
  Result := TValue.CreateNum(ID);
end;

{ v1.11.35: gui2.checkboxGetChecked(id) -> bool }
function Native_Gui2_CheckboxGetChecked(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 1 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiCheckbox) then Exit;
  Result := TValue.CreateBool(TGuiCheckbox(W).Checked);
end;

{ v1.11.35: gui2.checkboxSetChecked(id, bool) -> bool }
function Native_Gui2_CheckboxSetChecked(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 2 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  if TValue(Args[1]).DataType <> dtBoolean then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiCheckbox) then Exit;
  TGuiCheckbox(W).Checked := TValue(Args[1]).BoolVal;
  Result := TValue.CreateBool(True);
end;

{ v1.11.35: gui2.radio(x, y, caption, [group_id], [checked], [r], [g], [b]) -> id }
function Native_Gui2_Radio(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  W: TGuiSDLWindow;
  Widget: TGuiRadio;
  X, Y, ID: Integer;
  R, G, B: Integer;
  Caption: string;
  GroupId: Integer;
  Checked: Boolean;
begin
  Result := TValue.CreateNum(0);
  if (Args.Count < 3) or (Args.Count > 8) then begin GuiSetErr('radio: expected 3-8 args'); Exit; end;
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Windows)) then begin GuiSetErr('radio: call gui2.init() first'); Exit; end;
  if TValue(Args[2]).DataType <> dtString then begin GuiSetErr('radio: caption must be string'); Exit(TValue.CreateNum(-1)); end;
  X := Trunc(TValue(Args[0]).NumVal);
  Y := Trunc(TValue(Args[1]).NumVal);
  Caption := TValue(Args[2]).StrVal;
  GroupId := 0;
  if (Args.Count >= 4) and (TValue(Args[3]).DataType = dtNumeric) then
    GroupId := Trunc(TValue(Args[3]).NumVal);
  Checked := False;
  if (Args.Count >= 5) and (TValue(Args[4]).DataType = dtBoolean) then
    Checked := TValue(Args[4]).BoolVal;
  R := 40; G := 40; B := 60;
  if (Args.Count >= 6) and (TValue(Args[5]).DataType = dtNumeric) then R := Trunc(TValue(Args[5]).NumVal);
  if (Args.Count >= 7) and (TValue(Args[6]).DataType = dtNumeric) then G := Trunc(TValue(Args[6]).NumVal);
  if (Args.Count >= 8) and (TValue(Args[7]).DataType = dtNumeric) then B := Trunc(TValue(Args[7]).NumVal);
  if not Assigned(GGuiSDL.Font) then
  begin
    GGuiSDL.LastError := 'radio: font not loaded, call gui2.setFont() first';
    Exit(TValue.CreateNum(-1));
  end;
  W := GuiCurrentWindow;
  if not Assigned(W) or not Assigned(W.Widgets) then begin GGuiSDL.LastError := 'radio: no window, call gui2.window() first'; Exit(TValue.CreateNum(-1)); end;
  ID := GGuiSDL.NextWidgetID;
  Inc(GGuiSDL.NextWidgetID);
  Widget := TGuiRadio.Create(ID, W, X, Y, Caption, GroupId, Checked, UInt8(R), UInt8(G), UInt8(B));
  W.Widgets.Add(Widget);
  if Checked then Widget.SelectSelf;
  Result := TValue.CreateNum(ID);
end;

{ v1.11.35: gui2.radioGetChecked(id) -> bool }
function Native_Gui2_RadioGetChecked(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 1 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiRadio) then Exit;
  Result := TValue.CreateBool(TGuiRadio(W).Checked);
end;

{ v1.11.35: gui2.radioSetChecked(id, bool) -> bool (auto-uncheck siblings) }
function Native_Gui2_RadioSetChecked(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiWidget;
begin
  Result := TValue.CreateBool(False);
  if Args.Count <> 2 then Exit;
  if TValue(Args[0]).DataType <> dtNumeric then Exit;
  if TValue(Args[1]).DataType <> dtBoolean then Exit;
  W := GuiFindWidget(Trunc(TValue(Args[0]).NumVal));
  if not Assigned(W) then Exit;
  if not (W is TGuiRadio) then Exit;
  if TValue(Args[1]).BoolVal then
    TGuiRadio(W).SelectSelf
  else
    TGuiRadio(W).Checked := False;
  Result := TValue.CreateBool(True);
end;

{ v1.12.7: route mouse wheel to topmost scroll container under cursor }
procedure GuiRouteWheel(WheelDX, WheelDY: Integer);
var
  Idx, I: Integer;
  W: TGuiSDLWindow;
  Widget: TGuiWidget;
  SC: TGuiScrollContainer;
  MX, MY, Step: Integer;
begin
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Windows)) then Exit;
  Idx := GGuiSDL.Windows.IndexOf(GGuiSDL.FocusedWindowID);
  if Idx < 0 then Exit;
  W := GGuiSDL.Windows.Data[Idx];
  if not Assigned(W) or not Assigned(W.Widgets) then Exit;
  MX := GGuiSDL.LastMouseX;
  MY := GGuiSDL.LastMouseY;
  Step := 30;  { pixels per wheel notch }
  for I := W.Widgets.Count - 1 downto 0 do
  begin
    Widget := TGuiWidget(W.Widgets[I]);
    if not (Widget is TGuiScrollContainer) then Continue;
    if not Widget.Visible then Continue;
    if (MX < Widget.X) or (MX > Widget.X + Widget.W) or
       (MY < Widget.Y) or (MY > Widget.Y + Widget.H) then Continue;
    SC := TGuiScrollContainer(Widget);
    { wheel up (DY>0) = scroll content down = ScrollY decreases }
    SC.ScrollY := SC.ScrollY - WheelDY * Step;
    if WheelDX <> 0 then
      SC.ScrollX := SC.ScrollX - WheelDX * Step;
    SC.ClampScroll;  { v1.13.2: both min and max bounds }
    Exit;
  end;
end;

function Native_Gui2_Poll(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  HasEvent: Int32;
  EvType: UInt32;
  KeyCode: Int32;
  ModBits: UInt16;
  MouseBtn: UInt8;
  MX, MY: Int32;
  { v1.11.14: text input + key state }
  TmpPtr: PAnsiChar;
  TextStr, KeyName: string;
  KIdx: Integer;
begin
  { v1.11.20: cache CallEnv for widget callback invocation }
  GGuiPollCallEnv := CallEnv;
  Result := TValue.CreateStr('none');
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.EventBuf)) then Exit;
  if GGuiSDL.IsClosed then Exit(TValue.CreateStr('quit'));
  HasEvent := GGuiSDL.pPollEvent(GGuiSDL.EventBuf);
  if HasEvent = 0 then Exit;
  EvType := PUInt32(GGuiSDL.EventBuf)^;
  case EvType of
    SDL_TEXTINPUT:
      begin
        { v1.11.14: UTF-8 text at offset 12, up to 32 bytes }
        TmpPtr := PAnsiChar(PByte(GGuiSDL.EventBuf) + 12);
        TextStr := '';
        while (TmpPtr^ <> #0) and (Length(TextStr) < 32) do
        begin
          TextStr := TextStr + TmpPtr^;
          Inc(TmpPtr);
        end;
        { v1.11.17: dispatch text to focused widget }
        GuiDispatchText(TextStr);
        Exit(TValue.CreateStr('textinput:' + TextStr));
      end;
    SDL_QUIT_EVENT:
      Exit(TValue.CreateStr('quit'));
    SDL_KEYDOWN:
      begin
        KeyCode := PInt32(PByte(GGuiSDL.EventBuf) + 20)^;
        ModBits := PUInt16(PByte(GGuiSDL.EventBuf) + 24)^;
        GGuiSDL.ModState := ModBits;
        KeyName := GuiKeyName(KeyCode);
        { v1.11.14: track pressed keys for gui2.keyDown() }
        if Assigned(GGuiSDL.PressedKeys) then
          if GGuiSDL.PressedKeys.IndexOf(KeyName) < 0 then
            GGuiSDL.PressedKeys.Add(KeyName);
        { v1.11.17: Tab navigation, then dispatch to focused widget }
        if KeyName = 'TAB' then
        begin
          if (GGuiSDL.ModState and KMOD_SHIFT) <> 0 then
            GuiFocusNext(True)
          else
            GuiFocusNext(False);
        end;
        GuiDispatchKey(KeyName, True);
        Exit(TValue.CreateStr('key:' + KeyName));
      end;
    SDL_KEYUP:
      begin
        KeyCode := PInt32(PByte(GGuiSDL.EventBuf) + 20)^;
        ModBits := PUInt16(PByte(GGuiSDL.EventBuf) + 24)^;
        GGuiSDL.ModState := ModBits;
        KeyName := GuiKeyName(KeyCode);
        { v1.11.14: release key }
        if Assigned(GGuiSDL.PressedKeys) then
        begin
          KIdx := GGuiSDL.PressedKeys.IndexOf(KeyName);
          if KIdx >= 0 then GGuiSDL.PressedKeys.Delete(KIdx);
        end;
        { v1.11.17: dispatch keyup to focused widget }
        GuiDispatchKey(KeyName, False);
        Exit(TValue.CreateStr('keyup:' + KeyName));
      end;
    SDL_MOUSEWHEEL:
      begin
        { v1.12.7: route wheel to hovered scroll container }
        GuiRouteWheel(PInt32(PByte(GGuiSDL.EventBuf) + 16)^,
                      PInt32(PByte(GGuiSDL.EventBuf) + 20)^);
        Exit(TValue.CreateStr('wheel'));
      end;
    SDL_MOUSEMOTION:
      begin
        MX := PInt32(PByte(GGuiSDL.EventBuf) + 20)^;
        MY := PInt32(PByte(GGuiSDL.EventBuf) + 24)^;
        GGuiSDL.LastMouseX := MX;
        GGuiSDL.LastMouseY := MY;
        { v1.11.19: update Hovered flag for all widgets in focused window }
        GuiUpdateHover(MX, MY);
        { v1.11.16: dispatch to captured widget (drag) -- Down=true, no click }
        GuiDispatchMouse(MX, MY, 0, True);
        Exit(TValue.CreateStr('mousemove'));
      end;
    SDL_MOUSEBUTTONDOWN:
      begin
        MouseBtn := PUInt8(PByte(GGuiSDL.EventBuf) + 16)^;
        if (MouseBtn >= 1) and (MouseBtn <= 3) then
          GGuiSDL.MouseButtonState := GGuiSDL.MouseButtonState or (UInt32(1) shl (MouseBtn - 1));
        MX := PInt32(PByte(GGuiSDL.EventBuf) + 20)^;
        MY := PInt32(PByte(GGuiSDL.EventBuf) + 24)^;
        GGuiSDL.LastMouseX := MX;
        GGuiSDL.LastMouseY := MY;
        { v1.11.16: dispatch mousedown -- widget captures }
        GuiDispatchMouse(MX, MY, MouseBtn, True);
        Exit(TValue.CreateStr('mousedown:' + IntToStr(MouseBtn)));
      end;
    SDL_MOUSEBUTTONUP:
      begin
        MouseBtn := PUInt8(PByte(GGuiSDL.EventBuf) + 16)^;
        if (MouseBtn >= 1) and (MouseBtn <= 3) then
          GGuiSDL.MouseButtonState := GGuiSDL.MouseButtonState and not (UInt32(1) shl (MouseBtn - 1));
        MX := PInt32(PByte(GGuiSDL.EventBuf) + 20)^;
        MY := PInt32(PByte(GGuiSDL.EventBuf) + 24)^;
        { v1.11.16: dispatch mouseup -- release capture }
        GuiDispatchMouse(MX, MY, MouseBtn, False);
        Exit(TValue.CreateStr('mouseup:' + IntToStr(MouseBtn)));
      end;
  end;
end;

function Native_Gui2_IsOpen(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var W: TGuiSDLWindow;
begin
  W := GuiCurrentWindow;
  Result := TValue.CreateBool(
    Assigned(W) and Assigned(W.Window) and (not W.IsClosed));
end;

function Native_Gui2_Clear(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  R, G, B, A: Integer;
begin
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Renderer)) then
    Exit(TValue.CreateBool(False));
  R := 0; G := 0; B := 0; A := 255;
  if Args.Count >= 3 then
  begin
    R := Trunc(TValue(Args[0]).NumVal);
    G := Trunc(TValue(Args[1]).NumVal);
    B := Trunc(TValue(Args[2]).NumVal);
  end;
  if Args.Count >= 4 then A := Trunc(TValue(Args[3]).NumVal);
  GGuiSDL.pSetRenderDrawColor(GGuiSDL.Renderer,
    UInt8(R), UInt8(G), UInt8(B), UInt8(A));
  GGuiSDL.pRenderClear(GGuiSDL.Renderer);
  Result := TValue.CreateBool(True);
end;

function Native_Gui2_Present(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if Assigned(GGuiSDL) and Assigned(GGuiSDL.Renderer) then
    GGuiSDL.pRenderPresent(GGuiSDL.Renderer);
  Result := TValue.CreateBool(True);
end;

function Native_Gui2_SetTitle(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then
    Exit(TValue.CreateBool(False));
  if Assigned(GGuiSDL) and Assigned(GGuiSDL.Window) then
    GGuiSDL.pSetWindowTitle(GGuiSDL.Window,
      PAnsiChar(AnsiString(TValue(Args[0]).StrVal)));
  Result := TValue.CreateBool(True);
end;

function Native_Gui2_Delay(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
    Exit(TValue.CreateBool(False));
  if Assigned(GGuiSDL) and Assigned(GGuiSDL.pDelay) then
    GGuiSDL.pDelay(UInt32(Trunc(TValue(Args[0]).NumVal)));
  Result := TValue.CreateBool(True);
end;

function Native_Gui2_GetTicks(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if Assigned(GGuiSDL) and Assigned(GGuiSDL.pGetTicks) then
    Exit(TValue.CreateNum(GGuiSDL.pGetTicks()));
  Result := TValue.CreateNum(0);
end;

function Native_Gui2_Close(Args: TObjectList; CallEnv: TSymbolTable): TValue;
{ Close all windows, keep SDL initialized. }
var I: Integer; W: TGuiSDLWindow;
begin
  if Assigned(GGuiSDL) and Assigned(GGuiSDL.Windows) then
  begin
    for I := 0 to GGuiSDL.Windows.Count - 1 do
    begin
      W := GGuiSDL.Windows.Data[I];
      if Assigned(W) then
      begin
        if Assigned(W.Renderer) and Assigned(GGuiSDL.pDestroyRenderer) then
          try GGuiSDL.pDestroyRenderer(W.Renderer); except end;
        if Assigned(W.Window) and Assigned(GGuiSDL.pDestroyWindow) then
          try GGuiSDL.pDestroyWindow(W.Window); except end;
        W.Free;
      end;
    end;
    GGuiSDL.Windows.Clear;
    GGuiSDL.FocusedWindowID := 0;
    GGuiSDL.Window := nil;
    GGuiSDL.Renderer := nil;
    GGuiSDL.EventBuf := nil;
  end;
  Result := TValue.CreateBool(True);
end;

function Native_Gui2_Quit(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if Assigned(GGuiSDL) then
  begin
    GGuiSDL.EnsureCleanup;
    FreeAndNil(GGuiSDL);
  end;
  Result := TValue.CreateBool(True);
end;

function Native_Gui2_Rect(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  X, Y, W, H, R, G, B: Integer;
  Rect: TSDL_Rect;
begin
  Result := TValue.CreateBool(False);
  if (Args.Count < 7) or (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Renderer)) then Exit;
  X := Trunc(TValue(Args[0]).NumVal);
  Y := Trunc(TValue(Args[1]).NumVal);
  W := Trunc(TValue(Args[2]).NumVal);
  H := Trunc(TValue(Args[3]).NumVal);
  R := Trunc(TValue(Args[4]).NumVal);
  G := Trunc(TValue(Args[5]).NumVal);
  B := Trunc(TValue(Args[6]).NumVal);
  GGuiSDL.pSetRenderDrawColor(GGuiSDL.Renderer, UInt8(R), UInt8(G), UInt8(B), 255);
  Rect.x := Gui2Scale(X); Rect.y := Gui2Scale(Y); Rect.w := Gui2Scale(W); Rect.h := Gui2Scale(H);
  GGuiSDL.pRenderFillRect(GGuiSDL.Renderer, @Rect);
  Result := TValue.CreateBool(True);
end;

function Native_Gui2_OutlineRect(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  X, Y, W, H, R, G, B: Integer;
  Rect: TSDL_Rect;
begin
  Result := TValue.CreateBool(False);
  if (Args.Count < 7) or (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Renderer)) then Exit;
  X := Trunc(TValue(Args[0]).NumVal);
  Y := Trunc(TValue(Args[1]).NumVal);
  W := Trunc(TValue(Args[2]).NumVal);
  H := Trunc(TValue(Args[3]).NumVal);
  R := Trunc(TValue(Args[4]).NumVal);
  G := Trunc(TValue(Args[5]).NumVal);
  B := Trunc(TValue(Args[6]).NumVal);
  GGuiSDL.pSetRenderDrawColor(GGuiSDL.Renderer, UInt8(R), UInt8(G), UInt8(B), 255);
  Rect.x := Gui2Scale(X); Rect.y := Gui2Scale(Y); Rect.w := Gui2Scale(W); Rect.h := Gui2Scale(H);
  GGuiSDL.pRenderDrawRect(GGuiSDL.Renderer, @Rect);
  Result := TValue.CreateBool(True);
end;

function Native_Gui2_Line(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  X1, Y1, X2, Y2, R, G, B: Integer;
begin
  Result := TValue.CreateBool(False);
  if (Args.Count < 7) or (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Renderer)) then Exit;
  X1 := Trunc(TValue(Args[0]).NumVal);
  Y1 := Trunc(TValue(Args[1]).NumVal);
  X2 := Trunc(TValue(Args[2]).NumVal);
  Y2 := Trunc(TValue(Args[3]).NumVal);
  R := Trunc(TValue(Args[4]).NumVal);
  G := Trunc(TValue(Args[5]).NumVal);
  B := Trunc(TValue(Args[6]).NumVal);
  GGuiSDL.pSetRenderDrawColor(GGuiSDL.Renderer, UInt8(R), UInt8(G), UInt8(B), 255);
  GGuiSDL.pRenderDrawLine(GGuiSDL.Renderer, X1, Y1, X2, Y2);
  Result := TValue.CreateBool(True);
end;

function Native_Gui2_Point(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  X, Y, R, G, B: Integer;
begin
  Result := TValue.CreateBool(False);
  if (Args.Count < 5) or (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Renderer)) then Exit;
  X := Trunc(TValue(Args[0]).NumVal);
  Y := Trunc(TValue(Args[1]).NumVal);
  R := Trunc(TValue(Args[2]).NumVal);
  G := Trunc(TValue(Args[3]).NumVal);
  B := Trunc(TValue(Args[4]).NumVal);
  GGuiSDL.pSetRenderDrawColor(GGuiSDL.Renderer, UInt8(R), UInt8(G), UInt8(B), 255);
  GGuiSDL.pRenderDrawPoint(GGuiSDL.Renderer, X, Y);
  Result := TValue.CreateBool(True);
end;

function Native_Gui2_MouseX(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var x, y: Int32;
begin
  if not Assigned(GGuiSDL) then Exit(TValue.CreateNum(0));
  if Assigned(GGuiSDL.pGetMouseState) then
  begin
    x := 0; y := 0;
    GGuiSDL.pGetMouseState(@x, @y);
    Exit(TValue.CreateNum(Gui2Unscale(x)));
  end;
  Result := TValue.CreateNum(GGuiSDL.LastMouseX);
end;

function Native_Gui2_MouseY(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var x, y: Int32;
begin
  if not Assigned(GGuiSDL) then Exit(TValue.CreateNum(0));
  if Assigned(GGuiSDL.pGetMouseState) then
  begin
    x := 0; y := 0;
    GGuiSDL.pGetMouseState(@x, @y);
    Exit(TValue.CreateNum(Gui2Unscale(y)));
  end;
  Result := TValue.CreateNum(GGuiSDL.LastMouseY);
end;

function Native_Gui2_MouseButton(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Btn: Integer;
  x, y: Int32;
  St: UInt32;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
    Exit(TValue.CreateBool(False));
  if not Assigned(GGuiSDL) then Exit(TValue.CreateBool(False));
  Btn := Trunc(TValue(Args[0]).NumVal);
  if (Btn < 1) or (Btn > 3) then Exit(TValue.CreateBool(False));
  if Assigned(GGuiSDL.pGetMouseState) then
  begin
    x := 0; y := 0;
    St := GGuiSDL.pGetMouseState(@x, @y);
    Exit(TValue.CreateBool((St and (UInt32(1) shl (Btn - 1))) <> 0));
  end;
  Result := TValue.CreateBool((GGuiSDL.MouseButtonState and (UInt32(1) shl (Btn - 1))) <> 0);
end;

function Native_Gui2_KeyMod(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var Name: string; Mask: UInt16;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then
    Exit(TValue.CreateBool(False));
  if not Assigned(GGuiSDL) then Exit(TValue.CreateBool(False));
  Name := UpperCase(Trim(TValue(Args[0]).StrVal));
  if Name = 'SHIFT' then Mask := KMOD_SHIFT
  else if Name = 'CTRL' then Mask := KMOD_CTRL
  else if Name = 'ALT' then Mask := KMOD_ALT
  else Exit(TValue.CreateBool(False));
  Result := TValue.CreateBool((GGuiSDL.ModState and Mask) <> 0);
end;

function Native_Gui2_KeyName(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var Code: Integer;
begin
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then
    Exit(TValue.CreateStr(''));
  Code := Trunc(TValue(Args[0]).NumVal);
  Result := TValue.CreateStr(GuiKeyName(Code));
end;

function Native_Gui2_SetFont(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Path, SafePath: string;
  Size: Integer;
begin
  Result := TValue.CreateBool(False);
  if (Args.Count < 1) or (Args.Count > 2) or
     (TValue(Args[0]).DataType <> dtString) then begin if Assigned(GGuiSDL) then GGuiSDL.LastError := 'setFont: expected (path[, size])' else GuiBootstrapLastError := 'setFont: expected (path[, size])'; Exit; end;
  Path := TValue(Args[0]).StrVal;
  Size := 16;
  if (Args.Count = 2) and (TValue(Args[1]).DataType = dtNumeric) then
    Size := Trunc(TValue(Args[1]).NumVal);
  if Size <= 0 then Size := 16;
  if not GuiSDLEnsureInit then begin if Assigned(GGuiSDL) then GGuiSDL.LastError := 'setFont: SDL init failed' else GuiBootstrapLastError := 'setFont: SDL init failed'; Exit; end;
  if not GuiSDLEnsureTTF then begin GGuiSDL.LastError := 'setFont: TTF init failed'; Exit; end;
  if (Length(Path) > 0) and (Path[1] = '/') then
    SafePath := Path
  else
  begin
    try SafePath := GetSafeSandboxedPath(Path);
  except on E: Exception do begin GGuiSDL.LastError := 'setFont: sandbox reject: ' + E.Message; Exit; end; end;
  end;
  if Assigned(GGuiSDL.Font) and Assigned(GGuiSDL.pTTF_CloseFont) then
  begin
    try GGuiSDL.pTTF_CloseFont(GGuiSDL.Font); except end;
    GGuiSDL.Font := nil;
  end;
  GGuiSDL.Font := GGuiSDL.pTTF_OpenFont(
    PAnsiChar(AnsiString(SafePath)), Int32(Gui2Scale(Size)));
  if not Assigned(GGuiSDL.Font) then
  begin
    GGuiSDL.LastError := 'TTF_OpenFont: ' + SafePath;
    Exit(TValue.CreateBool(False));
  end;
  GGuiSDL.FontPath := SafePath;
  GGuiSDL.FontSize := Size;
  Result := TValue.CreateBool(True);
end;

{ v1.11.49: native -- read + clear gui2 last error }
function Native_Gui2_GetLastError(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  if GuiBootstrapLastError <> '' then
  begin
    Result := TValue.CreateStr(GuiBootstrapLastError);
    GuiBootstrapLastError := '';
  end
  else if Assigned(GGuiSDL) then
  begin
    Result := TValue.CreateStr(GGuiSDL.LastError);
    GGuiSDL.LastError := '';
  end
  else
    Result := TValue.CreateStr('');
end;

{ v1.11.19: helper -- draw text at position (reusable for widgets) }
procedure GuiDrawTextAt(St: TGuiSDLState; X, Y: Integer;
  const Text: string; R, G, B: UInt8);
var
  Surf, Tex: Pointer;
  Color: TSDL_Color;
  SrcRect, DstRect: TSDL_Rect;
  TexW, TexH: Int32;
begin
  if not Assigned(St) or (Text = '') then Exit;
  if not Assigned(St.Renderer) or not Assigned(St.Font) then Exit;
  if not Assigned(St.pTTF_RenderText_Blended) then Exit;
  Color.r := R; Color.g := G; Color.b := B; Color.a := 255;
  Surf := St.pTTF_RenderText_Blended(St.Font,
    PAnsiChar(AnsiString(Text)), Color);
  if not Assigned(Surf) then Exit;
  try
    TexW := 0; TexH := 0;
    if Assigned(St.pTTF_SizeText) then
      St.pTTF_SizeText(St.Font, PAnsiChar(AnsiString(Text)), @TexW, @TexH);
    if (TexW <= 0) or (TexH <= 0) then Exit;
    if not Assigned(St.pCreateTextureFromSurface) then Exit;
    Tex := St.pCreateTextureFromSurface(St.Renderer, Surf);
    if Assigned(Tex) then
    begin
      try
        SrcRect.x := 0; SrcRect.y := 0; SrcRect.w := TexW; SrcRect.h := TexH;
        DstRect.x := X; DstRect.y := Y; DstRect.w := TexW; DstRect.h := TexH;
        St.pRenderCopy(St.Renderer, Tex, @SrcRect, @DstRect);
      finally
        St.pDestroyTexture(Tex);
      end;
    end;
  finally
    St.pFreeSurface(Surf);
  end;
end;

function Native_Gui2_Text(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  X, Y, R, G, B: Integer;
  TextStr: string;
begin
  Result := TValue.CreateBool(False);
  if (Args.Count < 6) or (not Assigned(GGuiSDL)) then Exit;
  if (not Assigned(GGuiSDL.Renderer)) or (not Assigned(GGuiSDL.Font)) then Exit;
  if not Assigned(GGuiSDL.pTTF_RenderText_Blended) then Exit;
  if TValue(Args[2]).DataType <> dtString then Exit;
  X := Gui2Scale(Trunc(TValue(Args[0]).NumVal));
  Y := Gui2Scale(Trunc(TValue(Args[1]).NumVal));
  TextStr := TValue(Args[2]).StrVal;
  R := Trunc(TValue(Args[3]).NumVal);
  G := Trunc(TValue(Args[4]).NumVal);
  B := Trunc(TValue(Args[5]).NumVal);
  if TextStr = '' then Exit(TValue.CreateBool(True));
  { v1.11.19: delegate to helper }
  GuiDrawTextAt(GGuiSDL, X, Y, TextStr, UInt8(R), UInt8(G), UInt8(B));
  Result := TValue.CreateBool(True);
end;

function Native_Gui2_MeasureText(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  TextStr: string;
  W, H: Int32;
  D: TDictValue;
begin
  Result := TValue.CreateNull;
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then Exit;
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Font)) then Exit;
  if not Assigned(GGuiSDL.pTTF_SizeText) then Exit;
  TextStr := TValue(Args[0]).StrVal;
  W := 0; H := 0;
  GGuiSDL.pTTF_SizeText(GGuiSDL.Font, PAnsiChar(AnsiString(TextStr)), @W, @H);
  D := TDictValue.Create;
  try
    D.SetValue('w', TValue.CreateNum(W));
    D.SetValue('h', TValue.CreateNum(H));
    Result := TValue.CreateDict(D);
  except
    D.Free;
    raise;
  end;
end;

function Native_Gui2_LoadTexture(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Path, SafePath: string;
  Surf, Tex: Pointer;
  W, H: Int32;
  Entry: TGuiTextureEntry;
  NewID: Integer;
begin
  Result := TValue.CreateNum(0);
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then Exit;
  if not GuiSDLEnsureInit then Exit;
  if not GuiSDLEnsureImage then Exit;
  if not Assigned(GGuiSDL.Renderer) then Exit;
  if not Assigned(GGuiSDL.pCreateTextureFromSurface) then Exit;
  Path := TValue(Args[0]).StrVal;
  if (Length(Path) > 0) and (Path[1] = '/') then
    SafePath := Path
  else
  begin
    try SafePath := GetSafeSandboxedPath(Path);
    except Exit; end;
  end;
  Surf := GGuiSDL.pIMG_Load(PAnsiChar(AnsiString(SafePath)));
  if not Assigned(Surf) then Exit;
  try
    Tex := GGuiSDL.pCreateTextureFromSurface(GGuiSDL.Renderer, Surf);
    if not Assigned(Tex) then Exit;
    W := 0; H := 0;
    GGuiSDL.pQueryTexture(Tex, nil, nil, @W, @H);
    Entry := TGuiTextureEntry.Create(Tex, W, H);
    NewID := GGuiSDL.NextTexID;
    Inc(GGuiSDL.NextTexID);
    GGuiSDL.Textures.Add(NewID, Entry);
    Result := TValue.CreateNum(NewID);
  finally
    GGuiSDL.pFreeSurface(Surf);
  end;
end;

function Native_Gui2_TexSize(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  ID, Idx: Integer;
  Entry: TGuiTextureEntry;
  D: TDictValue;
begin
  Result := TValue.CreateNull;
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then Exit;
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Textures)) then Exit;
  ID := Trunc(TValue(Args[0]).NumVal);
  Idx := GGuiSDL.Textures.IndexOf(ID);
  if Idx < 0 then Exit;
  Entry := GGuiSDL.Textures.Data[Idx];
  D := TDictValue.Create;
  try
    D.SetValue('w', TValue.CreateNum(Entry.Width));
    D.SetValue('h', TValue.CreateNum(Entry.Height));
    Result := TValue.CreateDict(D);
  except
    D.Free;
    raise;
  end;
end;

function Native_Gui2_DrawTexture(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  ID, Idx, X, Y: Integer;
  Entry: TGuiTextureEntry;
  DstRect: TSDL_Rect;
begin
  Result := TValue.CreateBool(False);
  if (Args.Count < 3) or (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Renderer)) then Exit;
  if (not Assigned(GGuiSDL.Textures)) or (not Assigned(GGuiSDL.pRenderCopy)) then Exit;
  ID := Trunc(TValue(Args[0]).NumVal);
  X := Trunc(TValue(Args[1]).NumVal);
  Y := Trunc(TValue(Args[2]).NumVal);
  Idx := GGuiSDL.Textures.IndexOf(ID);
  if Idx < 0 then Exit;
  Entry := GGuiSDL.Textures.Data[Idx];
  if not Assigned(Entry.Tex) then Exit;
  DstRect.x := X; DstRect.y := Y;
  DstRect.w := Entry.Width; DstRect.h := Entry.Height;
  GGuiSDL.pRenderCopy(GGuiSDL.Renderer, Entry.Tex, nil, @DstRect);
  Result := TValue.CreateBool(True);
end;

function Native_Gui2_DrawTextureScaled(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  ID, Idx, X, Y, W, H: Integer;
  Entry: TGuiTextureEntry;
  DstRect: TSDL_Rect;
begin
  Result := TValue.CreateBool(False);
  if (Args.Count < 5) or (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Renderer)) then Exit;
  if (not Assigned(GGuiSDL.Textures)) or (not Assigned(GGuiSDL.pRenderCopy)) then Exit;
  ID := Trunc(TValue(Args[0]).NumVal);
  X := Gui2Scale(Trunc(TValue(Args[1]).NumVal));
  Y := Gui2Scale(Trunc(TValue(Args[2]).NumVal));
  W := Gui2Scale(Trunc(TValue(Args[3]).NumVal));
  H := Gui2Scale(Trunc(TValue(Args[4]).NumVal));
  Idx := GGuiSDL.Textures.IndexOf(ID);
  if Idx < 0 then Exit;
  Entry := GGuiSDL.Textures.Data[Idx];
  if not Assigned(Entry.Tex) then Exit;
  DstRect.x := X; DstRect.y := Y; DstRect.w := W; DstRect.h := H;
  GGuiSDL.pRenderCopy(GGuiSDL.Renderer, Entry.Tex, nil, @DstRect);
  Result := TValue.CreateBool(True);
end;

function Native_Gui2_FreeTexture(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  ID, Idx: Integer;
  Entry: TGuiTextureEntry;
begin
  Result := TValue.CreateBool(False);
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then Exit;
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.Textures)) then Exit;
  ID := Trunc(TValue(Args[0]).NumVal);
  Idx := GGuiSDL.Textures.IndexOf(ID);
  if Idx < 0 then Exit;
  Entry := GGuiSDL.Textures.Data[Idx];
  GGuiSDL.Textures.Delete(Idx);
  if Assigned(Entry) then
  begin
    if Assigned(Entry.Tex) and Assigned(GGuiSDL.pDestroyTexture) then
      try GGuiSDL.pDestroyTexture(Entry.Tex); except end;
    Entry.Free;
  end;
  Result := TValue.CreateBool(True);
end;

function Native_Gui2_LoadMusic(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Path, SafePath: string;
begin
  Result := TValue.CreateNum(0);
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then Exit;
  if not Assigned(GGuiSDL) then Exit;
  if GGuiSDL.LibHandle = NilHandle then Exit;
  if not GuiSDLEnsureMixer then Exit;
  Path := TValue(Args[0]).StrVal;
  if (Length(Path) > 0) and (Path[1] = '/') then
    SafePath := Path
  else
  begin
    try SafePath := GetSafeSandboxedPath(Path);
    except Exit; end;
  end;
  if Assigned(GGuiSDL.CurrentMusic) then
  begin
    if Assigned(GGuiSDL.pMix_HaltMusic) then try GGuiSDL.pMix_HaltMusic(); except end;
    if Assigned(GGuiSDL.pMix_FreeMusic) then
      try GGuiSDL.pMix_FreeMusic(GGuiSDL.CurrentMusic); except end;
    GGuiSDL.CurrentMusic := nil;
  end;
  GGuiSDL.CurrentMusic := GGuiSDL.pMix_LoadMUS(PAnsiChar(AnsiString(SafePath)));
  if not Assigned(GGuiSDL.CurrentMusic) then Exit;
  Result := TValue.CreateNum(1);
end;
//batas
function Native_Gui2_PlayMusic(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Loops: Integer;
  R: Int32;
begin
  Result := TValue.CreateBool(False);
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.CurrentMusic)) then Exit;
  if not Assigned(GGuiSDL.pMix_PlayMusic) then Exit;
  Loops := 0;
  if (Args.Count >= 1) and (TValue(Args[0]).DataType = dtNumeric) then
    Loops := Trunc(TValue(Args[0]).NumVal);
  R := GGuiSDL.pMix_PlayMusic(GGuiSDL.CurrentMusic, Loops);
  Result := TValue.CreateBool(R = 0);
end;

function Native_Gui2_PauseMusic(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  Result := TValue.CreateBool(False);
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.pMix_PauseMusic)) then Exit;
  GGuiSDL.pMix_PauseMusic();
  Result := TValue.CreateBool(True);
end;

function Native_Gui2_ResumeMusic(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  Result := TValue.CreateBool(False);
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.pMix_ResumeMusic)) then Exit;
  GGuiSDL.pMix_ResumeMusic();
  Result := TValue.CreateBool(True);
end;

function Native_Gui2_StopMusic(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  R: Int32;
begin
  Result := TValue.CreateBool(False);
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.pMix_HaltMusic)) then Exit;
  R := GGuiSDL.pMix_HaltMusic();
  Result := TValue.CreateBool(R = 0);
end;

function Native_Gui2_FreeMusic(Args: TObjectList; CallEnv: TSymbolTable): TValue;
begin
  Result := TValue.CreateBool(False);
  if not Assigned(GGuiSDL) then Exit;
  if Assigned(GGuiSDL.pMix_HaltMusic) then try GGuiSDL.pMix_HaltMusic(); except end;
  if Assigned(GGuiSDL.CurrentMusic) and Assigned(GGuiSDL.pMix_FreeMusic) then
  begin
    try GGuiSDL.pMix_FreeMusic(GGuiSDL.CurrentMusic); except end;
    GGuiSDL.CurrentMusic := nil;
    Result := TValue.CreateBool(True);
  end;
end;

function Native_Gui2_LoadSound(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  Path, SafePath: string;
  RW: Pointer;
  Chunk: Pointer;
  NewID: Integer;
begin
  Result := TValue.CreateNum(0);
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtString) then Exit;
  if not Assigned(GGuiSDL) then Exit;
  if GGuiSDL.LibHandle = NilHandle then Exit;
  if not GuiSDLEnsureMixer then Exit;
  if (not Assigned(GGuiSDL.SoundMap)) or (not Assigned(GGuiSDL.pSDL_RWFromFile)) then Exit;
  Path := TValue(Args[0]).StrVal;
  if (Length(Path) > 0) and (Path[1] = '/') then
    SafePath := Path
  else
  begin
    try SafePath := GetSafeSandboxedPath(Path);
    except Exit; end;
  end;
  RW := GGuiSDL.pSDL_RWFromFile(PAnsiChar(AnsiString(SafePath)), 'rb');
  if not Assigned(RW) then Exit;
  Chunk := GGuiSDL.pMix_LoadWAV_RW(RW, 1);
  if not Assigned(Chunk) then Exit;
  NewID := GGuiSDL.NextSoundID;
  Inc(GGuiSDL.NextSoundID);
  GGuiSDL.SoundMap.Add(NewID, Chunk);
  Result := TValue.CreateNum(NewID);
end;

function Native_Gui2_PlaySound(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  ID, Idx, Loops: Integer;
  Chunk: Pointer;
  R: Int32;
begin
  Result := TValue.CreateBool(False);
  if (Args.Count < 1) or (not Assigned(GGuiSDL)) then Exit;
  if (not Assigned(GGuiSDL.SoundMap)) or (not Assigned(GGuiSDL.pMix_PlayChannel)) then Exit;
  ID := Trunc(TValue(Args[0]).NumVal);
  Loops := 0;
  if (Args.Count >= 2) and (TValue(Args[1]).DataType = dtNumeric) then
    Loops := Trunc(TValue(Args[1]).NumVal);
  Idx := GGuiSDL.SoundMap.IndexOf(ID);
  if Idx < 0 then Exit;
  Chunk := GGuiSDL.SoundMap.Data[Idx];
  if not Assigned(Chunk) then Exit;
  R := GGuiSDL.pMix_PlayChannel(-1, Chunk, Loops);
  Result := TValue.CreateBool(R >= 0);
end;

function Native_Gui2_FreeSound(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var
  ID, Idx: Integer;
  Chunk: Pointer;
begin
  Result := TValue.CreateBool(False);
  if (Args.Count <> 1) or (not Assigned(GGuiSDL)) then Exit;
  if not Assigned(GGuiSDL.SoundMap) then Exit;
  ID := Trunc(TValue(Args[0]).NumVal);
  Idx := GGuiSDL.SoundMap.IndexOf(ID);
  if Idx < 0 then Exit;
  Chunk := GGuiSDL.SoundMap.Data[Idx];
  GGuiSDL.SoundMap.Delete(Idx);
  if Assigned(Chunk) and Assigned(GGuiSDL.pMix_FreeChunk) then
    try GGuiSDL.pMix_FreeChunk(Chunk); except end;
  Result := TValue.CreateBool(True);
end;

function Native_Gui2_MusicPos(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var R: Double;
begin
  Result := TValue.CreateNum(0);
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.pMix_GetMusicPosition)) then Exit;
  R := GGuiSDL.pMix_GetMusicPosition(nil);
  if R < 0 then R := 0;
  Result := TValue.CreateNum(R);
end;

function Native_Gui2_MusicDuration(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var R: Double;
begin
  Result := TValue.CreateNum(0);
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.CurrentMusic)) then Exit;
  if not Assigned(GGuiSDL.pMix_MusicDuration) then Exit;
  R := GGuiSDL.pMix_MusicDuration(GGuiSDL.CurrentMusic);
  if R < 0 then R := 0;
  Result := TValue.CreateNum(R);
end;

function Native_Gui2_SeekMusic(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var Pos: Double; R: Int32;
begin
  Result := TValue.CreateBool(False);
  if (Args.Count <> 1) or (TValue(Args[0]).DataType <> dtNumeric) then Exit;
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.pMix_SetMusicPosition)) then Exit;
  Pos := TValue(Args[0]).NumVal;
  if Pos < 0 then Pos := 0;
  R := GGuiSDL.pMix_SetMusicPosition(Pos);
  Result := TValue.CreateBool(R = 0);
end;

function Native_Gui2_MusicVolume(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var Vol, R: Integer;
begin
  Result := TValue.CreateNum(128);
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.pMix_VolumeMusic)) then Exit;
  if (Args.Count < 1) or (TValue(Args[0]).DataType <> dtNumeric) then
  begin
    R := GGuiSDL.pMix_VolumeMusic(-1);
    if R < 0 then R := 0;
    Exit(TValue.CreateNum(R));
  end;
  Vol := Trunc(TValue(Args[0]).NumVal);
  if Vol < 0 then Vol := 0;
  if Vol > 128 then Vol := 128;
  R := GGuiSDL.pMix_VolumeMusic(Vol);
  if R < 0 then R := 0;
  Result := TValue.CreateNum(R);
end;

function Native_Gui2_IsMusicPlaying(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var R: Int32;
begin
  Result := TValue.CreateBool(False);
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.pMix_PlayingMusic)) then Exit;
  R := GGuiSDL.pMix_PlayingMusic();
  Result := TValue.CreateBool(R = 1);
end;

function Native_Gui2_IsMusicPaused(Args: TObjectList; CallEnv: TSymbolTable): TValue;
var R: Int32;
begin
  Result := TValue.CreateBool(False);
  if (not Assigned(GGuiSDL)) or (not Assigned(GGuiSDL.pMix_PausedMusic)) then Exit;
  R := GGuiSDL.pMix_PausedMusic();
  Result := TValue.CreateBool(R = 1);
end;

procedure InitGui2Natives(Env: TSymbolTable);
var
  Gui2Def: TTypeDefinition;
  Gui2Inst: TInstanceValue;
  GEnvv: TSymbolTable;
begin
  GEnvv := Env;

  Gui2Def := TTypeDefinition.Create('Gui2Lib', tkClass);
  Gui2Def.Methods.Add('init', TVMFunction.Create);
  Gui2Def.Methods.Add('window', TVMFunction.Create);
  Gui2Def.Methods.Add('poll', TVMFunction.Create);
  Gui2Def.Methods.Add('isOpen', TVMFunction.Create);
  Gui2Def.Methods.Add('clear', TVMFunction.Create);
  Gui2Def.Methods.Add('present', TVMFunction.Create);
  Gui2Def.Methods.Add('setTitle', TVMFunction.Create);
  Gui2Def.Methods.Add('delay', TVMFunction.Create);
  Gui2Def.Methods.Add('getTicks', TVMFunction.Create);
  Gui2Def.Methods.Add('close', TVMFunction.Create);
  Gui2Def.Methods.Add('quit', TVMFunction.Create);
  Gui2Def.Methods.Add('rect', TVMFunction.Create);
  Gui2Def.Methods.Add('outlineRect', TVMFunction.Create);
  Gui2Def.Methods.Add('line', TVMFunction.Create);
  Gui2Def.Methods.Add('point', TVMFunction.Create);
  Gui2Def.Methods.Add('mouseX', TVMFunction.Create);
  Gui2Def.Methods.Add('mouseY', TVMFunction.Create);
  Gui2Def.Methods.Add('mouseButton', TVMFunction.Create);
  Gui2Def.Methods.Add('keyMod', TVMFunction.Create);
  Gui2Def.Methods.Add('keyName', TVMFunction.Create);
  Gui2Def.Methods.Add('setFont', TVMFunction.Create);
  Gui2Def.Methods.Add('text', TVMFunction.Create);
  Gui2Def.Methods.Add('measureText', TVMFunction.Create);
  Gui2Def.Methods.Add('loadTexture', TVMFunction.Create);
  Gui2Def.Methods.Add('texSize', TVMFunction.Create);
  Gui2Def.Methods.Add('drawTexture', TVMFunction.Create);
  Gui2Def.Methods.Add('drawTextureScaled', TVMFunction.Create);
  Gui2Def.Methods.Add('freeTexture', TVMFunction.Create);
  Gui2Def.Methods.Add('loadMusic', TVMFunction.Create);
  Gui2Def.Methods.Add('playMusic', TVMFunction.Create);
  Gui2Def.Methods.Add('pauseMusic', TVMFunction.Create);
  Gui2Def.Methods.Add('resumeMusic', TVMFunction.Create);
  Gui2Def.Methods.Add('stopMusic', TVMFunction.Create);
  Gui2Def.Methods.Add('freeMusic', TVMFunction.Create);
  Gui2Def.Methods.Add('loadSound', TVMFunction.Create);
  Gui2Def.Methods.Add('playSound', TVMFunction.Create);
  Gui2Def.Methods.Add('freeSound', TVMFunction.Create);
  Gui2Def.Methods.Add('musicPos', TVMFunction.Create);
  Gui2Def.Methods.Add('musicDuration', TVMFunction.Create);
  Gui2Def.Methods.Add('seekMusic', TVMFunction.Create);
  Gui2Def.Methods.Add('musicVolume', TVMFunction.Create);
  Gui2Def.Methods.Add('isMusicPlaying', TVMFunction.Create);
  Gui2Def.Methods.Add('isMusicPaused', TVMFunction.Create);
  Gui2Def.Methods.Add('getScale', TVMFunction.Create);
  Gui2Def.Methods.Add('setAutoScale', TVMFunction.Create);
  Gui2Def.Methods.Add('getAutoScale', TVMFunction.Create);
  Gui2Def.Methods.Add('newWindow', TVMFunction.Create);
  Gui2Def.Methods.Add('focusWindow', TVMFunction.Create);
  Gui2Def.Methods.Add('closeWindow', TVMFunction.Create);
  Gui2Def.Methods.Add('listWindows', TVMFunction.Create);
  Gui2Def.Methods.Add('getFocusedWindow', TVMFunction.Create);
  
  Gui2Inst := TInstanceValue.Create(Gui2Def);
  Gui2Inst.Members.DefineVar('init', TValue.CreateNative(@Native_Gui2_Init));
  Gui2Inst.Members.DefineVar('window', TValue.CreateNative(@Native_Gui2_Window));
  Gui2Inst.Members.DefineVar('poll', TValue.CreateNative(@Native_Gui2_Poll));
  { v1.11.14: text input + key state }
  Gui2Inst.Members.DefineVar('keyDown', TValue.CreateNative(@Native_Gui2_KeyDown));
  Gui2Inst.Members.DefineVar('textInputEnabled', TValue.CreateNative(@Native_Gui2_TextInputEnabled));
  { v1.11.15: widget toolkit }
  Gui2Inst.Members.DefineVar('placeholder', TValue.CreateNative(@Native_Gui2_Placeholder));
  Gui2Inst.Members.DefineVar('widgetCount', TValue.CreateNative(@Native_Gui2_WidgetCount));
  Gui2Inst.Members.DefineVar('widgetsDraw', TValue.CreateNative(@Native_Gui2_WidgetsDraw));
  { v1.11.43: theming }
  Gui2Inst.Members.DefineVar('widgetSetColors', TValue.CreateNative(@Native_Gui2_WidgetSetColors));
  Gui2Inst.Members.DefineVar('widgetSetHoverColor', TValue.CreateNative(@Native_Gui2_WidgetSetHoverColor));
  Gui2Inst.Members.DefineVar('widgetGetColors', TValue.CreateNative(@Native_Gui2_WidgetGetColors));
  Gui2Inst.Members.DefineVar('widgetSetPos', TValue.CreateNative(@Native_Gui2_WidgetSetPos));
  Gui2Inst.Members.DefineVar('widgetSetSize', TValue.CreateNative(@Native_Gui2_WidgetSetSize));
  Gui2Inst.Members.DefineVar('widgetSetVisible', TValue.CreateNative(@Native_Gui2_WidgetSetVisible));
  Gui2Inst.Members.DefineVar('widgetSetEnabled', TValue.CreateNative(@Native_Gui2_WidgetSetEnabled));
  Gui2Inst.Members.DefineVar('widgetGetBounds', TValue.CreateNative(@Native_Gui2_WidgetGetBounds));
  Gui2Inst.Members.DefineVar('widgetDestroy', TValue.CreateNative(@Native_Gui2_WidgetDestroy));
  { v1.11.42: layout API }
  Gui2Inst.Members.DefineVar('layoutFlow', TValue.CreateNative(@Native_Gui2_LayoutFlow));
  Gui2Inst.Members.DefineVar('layoutGrid', TValue.CreateNative(@Native_Gui2_LayoutGrid));
  { v1.11.16: event dispatch }
  Gui2Inst.Members.DefineVar('widgetGetClicks', TValue.CreateNative(@Native_Gui2_WidgetGetClicks));
  { v1.11.17: focus chain + keyboard dispatch }
  Gui2Inst.Members.DefineVar('widgetFocusNext', TValue.CreateNative(@Native_Gui2_WidgetFocusNext));
  Gui2Inst.Members.DefineVar('widgetFocus', TValue.CreateNative(@Native_Gui2_WidgetFocus));
  Gui2Inst.Members.DefineVar('widgetGetFocused', TValue.CreateNative(@Native_Gui2_WidgetGetFocused));
  Gui2Inst.Members.DefineVar('widgetGetKeyCount', TValue.CreateNative(@Native_Gui2_WidgetGetKeyCount));
  { v1.11.18: Button widget }
  Gui2Inst.Members.DefineVar('button', TValue.CreateNative(@Native_Gui2_Button));
  Gui2Inst.Members.DefineVar('scrollContainer', TValue.CreateNative(@Native_Gui2_ScrollContainer));
  Gui2Inst.Members.DefineVar('scrollContainerAdd', TValue.CreateNative(@Native_Gui2_ScrollContainerAdd));
  Gui2Inst.Members.DefineVar('scrollContainerSetScroll', TValue.CreateNative(@Native_Gui2_ScrollContainerSetScroll));
  Gui2Inst.Members.DefineVar('scrollContainerGetMax', TValue.CreateNative(@Native_Gui2_ScrollContainerGetMax));
  Gui2Inst.Members.DefineVar('scrollContainerRecompute', TValue.CreateNative(@Native_Gui2_ScrollContainerRecompute));
  Gui2Inst.Members.DefineVar('scrollContainerGetScroll', TValue.CreateNative(@Native_Gui2_ScrollContainerGetScroll));
  Gui2Inst.Members.DefineVar('scrollbar', TValue.CreateNative(@Native_Gui2_Scrollbar));
  Gui2Inst.Members.DefineVar('scrollbarSetRange', TValue.CreateNative(@Native_Gui2_ScrollbarSetRange));
  Gui2Inst.Members.DefineVar('scrollbarSetValue', TValue.CreateNative(@Native_Gui2_ScrollbarSetValue));
  Gui2Inst.Members.DefineVar('scrollbarGetValue', TValue.CreateNative(@Native_Gui2_ScrollbarGetValue));
  Gui2Inst.Members.DefineVar('scrollbarOnChange', TValue.CreateNative(@Native_Gui2_ScrollbarOnChange));
  Gui2Inst.Members.DefineVar('confirm', TValue.CreateNative(@Native_Gui2_Confirm));
  Gui2Inst.Members.DefineVar('alert', TValue.CreateNative(@Native_Gui2_Alert));
  Gui2Inst.Members.DefineVar('progressBar', TValue.CreateNative(@Native_Gui2_ProgressBar));
  Gui2Inst.Members.DefineVar('progressSetValue', TValue.CreateNative(@Native_Gui2_ProgressSetValue));
  Gui2Inst.Members.DefineVar('progressGetValue', TValue.CreateNative(@Native_Gui2_ProgressGetValue));
  Gui2Inst.Members.DefineVar('label', TValue.CreateNative(@Native_Gui2_Label));
  Gui2Inst.Members.DefineVar('labelGetText', TValue.CreateNative(@Native_Gui2_LabelGetText));
  Gui2Inst.Members.DefineVar('labelSetText', TValue.CreateNative(@Native_Gui2_LabelSetText));
  Gui2Inst.Members.DefineVar('labelSetColor', TValue.CreateNative(@Native_Gui2_LabelSetColor));
  Gui2Inst.Members.DefineVar('buttonSetCaption', TValue.CreateNative(@Native_Gui2_ButtonSetCaption));
  Gui2Inst.Members.DefineVar('buttonGetCaption', TValue.CreateNative(@Native_Gui2_ButtonGetCaption));
  { v1.11.20: onClick callback }
  Gui2Inst.Members.DefineVar('buttonOnClick', TValue.CreateNative(@Native_Gui2_ButtonOnClick));
  Gui2Inst.Members.DefineVar('buttonClearOnClick', TValue.CreateNative(@Native_Gui2_ButtonClearOnClick));
  { v1.11.21: Edit widget }
  Gui2Inst.Members.DefineVar('edit', TValue.CreateNative(@Native_Gui2_Edit));
  Gui2Inst.Members.DefineVar('editGetText', TValue.CreateNative(@Native_Gui2_EditGetText));
  Gui2Inst.Members.DefineVar('editSetText', TValue.CreateNative(@Native_Gui2_EditSetText));
  { v1.11.25: selection }
  Gui2Inst.Members.DefineVar('editGetSelection', TValue.CreateNative(@Native_Gui2_EditGetSelection));
  { v1.11.27: Memo widget }
  Gui2Inst.Members.DefineVar('memo', TValue.CreateNative(@Native_Gui2_Memo));
  Gui2Inst.Members.DefineVar('memoGetText', TValue.CreateNative(@Native_Gui2_MemoGetText));
  Gui2Inst.Members.DefineVar('memoSetText', TValue.CreateNative(@Native_Gui2_MemoSetText));
  Gui2Inst.Members.DefineVar('memoGetCursor', TValue.CreateNative(@Native_Gui2_MemoGetCursor));
  { v1.11.28: memo selection }
  Gui2Inst.Members.DefineVar('memoGetSelection', TValue.CreateNative(@Native_Gui2_MemoGetSelection));
  { v1.11.29: memo scrollbar }
  Gui2Inst.Members.DefineVar('memoSetScrollTop', TValue.CreateNative(@Native_Gui2_MemoSetScrollTop));
  Gui2Inst.Members.DefineVar('memoGetScrollTop', TValue.CreateNative(@Native_Gui2_MemoGetScrollTop));
  { v1.11.30: memo spacing config }
  Gui2Inst.Members.DefineVar('memoSetSpacing', TValue.CreateNative(@Native_Gui2_MemoSetSpacing));
  Gui2Inst.Members.DefineVar('memoGetSpacing', TValue.CreateNative(@Native_Gui2_MemoGetSpacing));
  { v1.11.31: memo word wrap }
  Gui2Inst.Members.DefineVar('memoSetWrap', TValue.CreateNative(@Native_Gui2_MemoSetWrap));
  Gui2Inst.Members.DefineVar('memoGetWrap', TValue.CreateNative(@Native_Gui2_MemoGetWrap));
  Gui2Inst.Members.DefineVar('memoGetVisualLineCount', TValue.CreateNative(@Native_Gui2_MemoGetVisualLineCount));
  { v1.11.32: memo line numbers }
  Gui2Inst.Members.DefineVar('memoSetLineNumbers', TValue.CreateNative(@Native_Gui2_MemoSetLineNumbers));
  Gui2Inst.Members.DefineVar('memoGetLineNumbers', TValue.CreateNative(@Native_Gui2_MemoGetLineNumbers));
  { v1.11.33: ComboBox widget }
  Gui2Inst.Members.DefineVar('combobox', TValue.CreateNative(@Native_Gui2_Combobox));
  Gui2Inst.Members.DefineVar('comboSetItems', TValue.CreateNative(@Native_Gui2_ComboSetItems));
  Gui2Inst.Members.DefineVar('comboGetItems', TValue.CreateNative(@Native_Gui2_ComboGetItems));
  Gui2Inst.Members.DefineVar('comboGetSelected', TValue.CreateNative(@Native_Gui2_ComboGetSelected));
  Gui2Inst.Members.DefineVar('comboSetSelected', TValue.CreateNative(@Native_Gui2_ComboSetSelected));
  Gui2Inst.Members.DefineVar('comboGetSelectedText', TValue.CreateNative(@Native_Gui2_ComboGetSelectedText));
  Gui2Inst.Members.DefineVar('comboIsOpen', TValue.CreateNative(@Native_Gui2_ComboIsOpen));
  { v1.11.34: ListBox widget }
  Gui2Inst.Members.DefineVar('listbox', TValue.CreateNative(@Native_Gui2_ListBox));
  Gui2Inst.Members.DefineVar('listSetItems', TValue.CreateNative(@Native_Gui2_ListSetItems));
  Gui2Inst.Members.DefineVar('listGetItems', TValue.CreateNative(@Native_Gui2_ListGetItems));
  Gui2Inst.Members.DefineVar('listGetSelected', TValue.CreateNative(@Native_Gui2_ListGetSelected));
  Gui2Inst.Members.DefineVar('listSetSelected', TValue.CreateNative(@Native_Gui2_ListSetSelected));
  Gui2Inst.Members.DefineVar('listGetSelectedText', TValue.CreateNative(@Native_Gui2_ListGetSelectedText));
  { v1.11.35: Checkbox + Radio widgets }
  Gui2Inst.Members.DefineVar('checkbox', TValue.CreateNative(@Native_Gui2_Checkbox));
  Gui2Inst.Members.DefineVar('checkboxGetChecked', TValue.CreateNative(@Native_Gui2_CheckboxGetChecked));
  Gui2Inst.Members.DefineVar('checkboxSetChecked', TValue.CreateNative(@Native_Gui2_CheckboxSetChecked));
  Gui2Inst.Members.DefineVar('radio', TValue.CreateNative(@Native_Gui2_Radio));
  Gui2Inst.Members.DefineVar('radioGetChecked', TValue.CreateNative(@Native_Gui2_RadioGetChecked));
  Gui2Inst.Members.DefineVar('radioSetChecked', TValue.CreateNative(@Native_Gui2_RadioSetChecked));
  Gui2Inst.Members.DefineVar('isOpen', TValue.CreateNative(@Native_Gui2_IsOpen));
  Gui2Inst.Members.DefineVar('clear', TValue.CreateNative(@Native_Gui2_Clear));
  Gui2Inst.Members.DefineVar('present', TValue.CreateNative(@Native_Gui2_Present));
  Gui2Inst.Members.DefineVar('setTitle', TValue.CreateNative(@Native_Gui2_SetTitle));
  Gui2Inst.Members.DefineVar('delay', TValue.CreateNative(@Native_Gui2_Delay));
  Gui2Inst.Members.DefineVar('getTicks', TValue.CreateNative(@Native_Gui2_GetTicks));
  Gui2Inst.Members.DefineVar('close', TValue.CreateNative(@Native_Gui2_Close));
  Gui2Inst.Members.DefineVar('quit', TValue.CreateNative(@Native_Gui2_Quit));
  Gui2Inst.Members.DefineVar('rect', TValue.CreateNative(@Native_Gui2_Rect));
  Gui2Inst.Members.DefineVar('outlineRect', TValue.CreateNative(@Native_Gui2_OutlineRect));
  Gui2Inst.Members.DefineVar('line', TValue.CreateNative(@Native_Gui2_Line));
  Gui2Inst.Members.DefineVar('point', TValue.CreateNative(@Native_Gui2_Point));
  Gui2Inst.Members.DefineVar('mouseX', TValue.CreateNative(@Native_Gui2_MouseX));
  Gui2Inst.Members.DefineVar('mouseY', TValue.CreateNative(@Native_Gui2_MouseY));
  Gui2Inst.Members.DefineVar('mouseButton', TValue.CreateNative(@Native_Gui2_MouseButton));
  Gui2Inst.Members.DefineVar('keyMod', TValue.CreateNative(@Native_Gui2_KeyMod));
  Gui2Inst.Members.DefineVar('keyName', TValue.CreateNative(@Native_Gui2_KeyName));
  Gui2Inst.Members.DefineVar('setFont', TValue.CreateNative(@Native_Gui2_SetFont));
  Gui2Inst.Members.DefineVar('getLastError', TValue.CreateNative(@Native_Gui2_GetLastError));
  Gui2Inst.Members.DefineVar('text', TValue.CreateNative(@Native_Gui2_Text));
  Gui2Inst.Members.DefineVar('measureText', TValue.CreateNative(@Native_Gui2_MeasureText));
  Gui2Inst.Members.DefineVar('loadTexture', TValue.CreateNative(@Native_Gui2_LoadTexture));
  Gui2Inst.Members.DefineVar('texSize', TValue.CreateNative(@Native_Gui2_TexSize));
  Gui2Inst.Members.DefineVar('drawTexture', TValue.CreateNative(@Native_Gui2_DrawTexture));
  Gui2Inst.Members.DefineVar('drawTextureScaled', TValue.CreateNative(@Native_Gui2_DrawTextureScaled));
  Gui2Inst.Members.DefineVar('freeTexture', TValue.CreateNative(@Native_Gui2_FreeTexture));
  Gui2Inst.Members.DefineVar('loadMusic', TValue.CreateNative(@Native_Gui2_LoadMusic));
  Gui2Inst.Members.DefineVar('playMusic', TValue.CreateNative(@Native_Gui2_PlayMusic));
  Gui2Inst.Members.DefineVar('pauseMusic', TValue.CreateNative(@Native_Gui2_PauseMusic));
  Gui2Inst.Members.DefineVar('resumeMusic', TValue.CreateNative(@Native_Gui2_ResumeMusic));
  Gui2Inst.Members.DefineVar('stopMusic', TValue.CreateNative(@Native_Gui2_StopMusic));
  Gui2Inst.Members.DefineVar('freeMusic', TValue.CreateNative(@Native_Gui2_FreeMusic));
  Gui2Inst.Members.DefineVar('loadSound', TValue.CreateNative(@Native_Gui2_LoadSound));
  Gui2Inst.Members.DefineVar('playSound', TValue.CreateNative(@Native_Gui2_PlaySound));
  Gui2Inst.Members.DefineVar('freeSound', TValue.CreateNative(@Native_Gui2_FreeSound));
  Gui2Inst.Members.DefineVar('musicPos', TValue.CreateNative(@Native_Gui2_MusicPos));
  Gui2Inst.Members.DefineVar('musicDuration', TValue.CreateNative(@Native_Gui2_MusicDuration));
  Gui2Inst.Members.DefineVar('seekMusic', TValue.CreateNative(@Native_Gui2_SeekMusic));
  Gui2Inst.Members.DefineVar('musicVolume', TValue.CreateNative(@Native_Gui2_MusicVolume));
  Gui2Inst.Members.DefineVar('isMusicPlaying', TValue.CreateNative(@Native_Gui2_IsMusicPlaying));
  Gui2Inst.Members.DefineVar('isMusicPaused', TValue.CreateNative(@Native_Gui2_IsMusicPaused));
  Gui2Inst.Members.DefineVar('getScale', TValue.CreateNative(@Native_Gui2_GetScale));
  Gui2Inst.Members.DefineVar('setAutoScale', TValue.CreateNative(@Native_Gui2_SetAutoScale));
  Gui2Inst.Members.DefineVar('getAutoScale', TValue.CreateNative(@Native_Gui2_GetAutoScale));
  Gui2Inst.Members.DefineVar('newWindow', TValue.CreateNative(@Native_Gui2_NewWindow));
  Gui2Inst.Members.DefineVar('focusWindow', TValue.CreateNative(@Native_Gui2_FocusWindow));
  Gui2Inst.Members.DefineVar('closeWindow', TValue.CreateNative(@Native_Gui2_CloseWindow));
  Gui2Inst.Members.DefineVar('listWindows', TValue.CreateNative(@Native_Gui2_ListWindows));
  Gui2Inst.Members.DefineVar('getFocusedWindow', TValue.CreateNative(@Native_Gui2_GetFocusedWindow));
  GEnvv.DefineVar('gui2', TValue.CreateObj(Gui2Inst));
end;

initialization
  pascak_engine.RegisterGui2Natives := @InitGui2Natives;
finalization
  if Assigned(GGuiSDL) then
  begin
    try GGuiSDL.EnsureCleanup; except end;
    try GGuiSDL.Free; except end;
    GGuiSDL := nil;
  end;
end.