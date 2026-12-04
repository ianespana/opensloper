{
  OpenSloper - parametric sewing pattern drafting
  Copyright (C) 2026 The OpenSloper authors

  This program is free software: you can redistribute it and/or modify
  it under the terms of the GNU General Public License as published by
  the Free Software Foundation, either version 3 of the License, or
  (at your option) any later version.

  This program is distributed in the hope that it will be useful,
  but WITHOUT ANY WARRANTY; without even the implied warranty of
  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
  GNU General Public License for more details.

  You should have received a copy of the GNU General Public License
  along with this program.  If not, see <https://www.gnu.org/licenses/>.
}

// Placing a Rotate, Mirror or Move Copy on the canvas (#49), with a ghost of
// the copies following the pointer:
// - Rotate: click the pivot, then where to turn to. The copies turn so the
//   sources' centre faces the pointer. The turn snaps so a copied point lands
//   on the line from the pivot to another point, or a copied straight edge
//   lies along another; else to whole degrees, or 15 with Coarse.
// - Move: click a base point, then where it goes; a point there gives
//   formulas that follow both. A second click on the base puts the copies
//   beside the sources.
// - Mirror: click a straight edge, or two points.
// The gesture so far is a TTransformPlace the canvas keeps; nothing changes
// until the last click, one undo step. Both editors' canvases use these. No
// LCL dependency.
unit Sloper.Editor.TransformPlace;

{$mode ObjFPC}{$H+}

interface

uses
  SysUtils, Sloper.Core.Geometry, Sloper.Core.Draft, Sloper.Core.Transform, Sloper.Core.Pattern, Sloper.Document.PatternDocument,
  Sloper.Editor.SelectionEdits;

type
  TVec2Lines = array of TVec2Array;

  // What has been picked so far
  TTransformPlace = record
    Kind: TTransformKind;
    Sources: TStringArray;
    // Rotate: the pivot; Mirror: the axis's first point; '' until picked
    PointKey: string;
    // Move: whether the base is picked, where, and the point it snapped to
    HasBase: boolean;
    Base: TVec2;
    BaseKey: string;
  end;

  // What the pointer would do where it is
  TTransformAim = record
    // A click there makes the copies Spec describes
    Ready: boolean;
    Spec: TTransformSpec;
    // The copies as they would be, in mm: edges as polylines, and points
    Lines: TVec2Lines;
    Points: TVec2Array;
    // Where the pointer snapped, to mark it
    HasMark: boolean;
    Mark: TVec2;
    // The objects the gesture is working with, to label
    Keys: TStringArray;
    // For the status bar: what to click, or the value a click gives
    Message: string;
  end;

  // What a click did
  TTransformClickResult = (tcPicked, tcMade, tcMissed);

const
  // As the editor methods name them
  TRANSFORM_KIND_NAMES: array[TTransformKind] of string = ('rotate', 'mirror', 'move');

function StartTransformPlace(Kind: TTransformKind; const Sources: TStringArray): TTransformPlace;
// The aim at At, Radius mm being how near counts. NoSnap turns snapping off;
// Coarse turns in steps of 15 degrees.
function TransformAim(Pattern: TPattern; const Place: TTransformPlace; const At: TVec2; Radius: double;
  NoSnap, Coarse: boolean): TTransformAim;
// A click at At: picks the next thing (tcPicked), makes the copies as one
// undo step (tcMade, Edit saying how it went, the gesture over), or finds
// nothing to pick (tcMissed, Message saying what to click)
function TransformClick(Document: TPatternDocument; var Place: TTransformPlace; const At: TVec2; Radius: double;
  NoSnap, Coarse: boolean; out Edit: TSelectionEdit; out Message: string): TTransformClickResult;
// What to click first, for the status bar
function TransformStartMessage(Kind: TTransformKind): string;

type
  // Dragging a copy changes its transform (#287): a Rotate's angle, a Move's
  // offset or a Mirror's axis angle, with the ghost and snapping of placing
  // it. Nothing changes until the drop, one undo step.
  TTransformDrag = record
    TransformKey: string;
    // The copy pressed, the point it copies ('' for an edge), and where the
    // press was
    CopyKey, SourceKey: string;
    Press: TVec2;
    // What moves with the pointer: a pressed point copy, else the press
    Grab: TVec2;
  end;

// True when the copy with CopyKey can be dragged to change its transform:
// every field the drag sets is a plain number and nothing is locked.
// Otherwise Message says why.
function StartTransformDrag(Pattern: TPattern; const CopyKey: string; const Press: TVec2; out Drag: TTransformDrag;
  out Message: string): boolean;
// The transform as a drag to At would leave it: Spec holds its new fields,
// with Kind; Ready when they can be set. NoSnap and Coarse are as for TransformAim.
function TransformDragAim(Pattern: TPattern; const Drag: TTransformDrag; const At: TVec2; Radius: double;
  NoSnap, Coarse: boolean): TTransformAim;
// Sets the fields TransformDragAim gives, as one undo step
function TransformDragDrop(Document: TPatternDocument; const Drag: TTransformDrag; const At: TVec2; Radius: double;
  NoSnap, Coarse: boolean): TSelectionEdit;

resourcestring
  rsPlacePickPivot = 'Rotate Copy: click the point to turn about; Escape cancels';
  rsPlaceTurn = 'Rotate Copy: %s°; click to place; Escape cancels';
  rsPlaceTurnOnto = 'Rotate Copy: %s°, %s on the line to %s; click to place';
  rsPlaceTurnAlong = 'Rotate Copy: %s°, %s along %s; click to place';
  rsPlacePickBase = 'Move Copy: click the point to move from; Escape cancels';
  rsPlaceMove = 'Move Copy: %s across, %s down; click to place; Escape cancels';
  rsPlaceMoveOnto = 'Move Copy: %s onto %s; click to place';
  rsPlaceMoveAside = 'Move Copy: click here again to put the copies beside, or move to place them';
  rsPlacePickAxis = 'Mirror Copy: click a straight edge, or the first of two points; Escape cancels';
  rsPlaceMirrorIn = 'Mirror Copy: in %s; click to place';
  rsPlacePickSecond = 'Mirror Copy: click the second point; Escape cancels';
  rsPlaceNotAPoint = 'Click a point';
  rsPlaceNotAnAxis = 'Click a straight edge or a point';
  rsDragTurn = '%s: %s°; release to place; Escape cancels';
  rsDragTurnOnto = '%s: %s°, %s on the line to %s; release to place';
  rsDragTurnAlong = '%s: %s°, %s along %s; release to place';
  rsDragMove = '%s: %s across, %s down; release to place; Escape cancels';
  rsDragMoveOnto = '%s: %s onto %s; release to place';
  rsDragMirror = '%s: mirrored in a line at %s°; release to place; Escape cancels';
  rsDragTransformStep = 'Change %s';
  rsDragTransformField = 'The %0:s of %1:s is a formula; change it in its properties';
  rsDragMirrorAxis = '%s mirrors in an edge or two points; change them in its properties';
  rsDragTransformFails = '%s cannot be worked out; change it in its properties';

implementation

uses
  Math, StrUtils, Sloper.Core.Bounds, Sloper.Core.Drag, Sloper.Core.Evaluator, Sloper.Core.Names, Sloper.Core.Units,
  Sloper.Editor.Scene,
  Sloper.Editor.Snap;

const
  // How finely the ghost's curves are drawn (mm)
  GHOST_TOLERANCE = 0.1;
  // A turn snaps in these steps when nothing else is near (degrees)
  FINE_TURN_STEP = 1;
  COARSE_TURN_STEP = 15;
  FREE_TURN_DECIMALS = 1;
  // Nearer than this to the pivot the pointer gives no direction (mm)
  MIN_TURN_REACH = 1E-6;
  // Turns nearer than this are the same (degrees)
  TIE_MARGIN = 1E-6;

type
  TTurnSnap = record
    Found: boolean;
    Angle, Gap: double;
    Moved, Target: string;
    OnLine: boolean;
    At: TVec2;
  end;

// A number written as formula text, with a point for its decimals
function TextValue(const Text: string): double;
var
  Formats: TFormatSettings;
begin
  Formats := DefaultFormatSettings;
  Formats.DecimalSeparator := '.';
  Result := StrToFloat(Text, Formats);
end;

function StartTransformPlace(Kind: TTransformKind; const Sources: TStringArray): TTransformPlace;
begin
  Result := Default(TTransformPlace);
  Result.Kind := Kind;
  Result.Sources := Copy(Sources);
end;

function TransformStartMessage(Kind: TTransformKind): string;
begin
  case Kind of
    tkRotate: Result := rsPlacePickPivot;
    tkMirror: Result := rsPlacePickAxis;
    else
      Result := rsPlacePickBase;
  end;
end;

function PointPlace(Pattern: TPattern; const Key: string; out At: TVec2): boolean;
var
  Node: TEvalNode;
begin
  Node := Pattern.FindNode(Key);
  Result := (Node is TPointObject) and Node.HasResult;
  if Result then
    At := TPointObject(Node).Position
  else
    At := Vec2(0, 0);
end;

// The sources' points, their edges' ends among them, and their edges
procedure SourceParts(Pattern: TPattern; const Sources: TStringArray; out Points, Edges: TStringArray);
var
  Key: string;
  Node: TEvalNode;

  procedure AddOnce(var List: TStringArray; const AKey: string);
  begin
    if IndexStr(AKey, List) < 0 then
      Insert(AKey, List, Length(List));
  end;

begin
  Points := nil;
  Edges := nil;
  for Key in Sources do
  begin
    Node := Pattern.FindNode(Key);
    if Node is TPointObject then
      AddOnce(Points, Key)
    else if Node is TEdgeObject then
    begin
      AddOnce(Edges, Key);
      AddOnce(Points, TEdgeObject(Node).StartKey);
      AddOnce(Points, TEdgeObject(Node).EndKey);
    end;
  end;
end;

// The copies Map would make
procedure GhostOf(Pattern: TPattern; const Sources: TStringArray; const Map: TAffine2; var Aim: TTransformAim);
var
  Points, Edges: TStringArray;
  Key: string;
  Line: TVec2Array;
  Index: integer;
  At: TVec2;
  Node: TEvalNode;
begin
  SourceParts(Pattern, Sources, Points, Edges);
  for Key in Points do
    if PointPlace(Pattern, Key, At) then
      Insert(Map.Apply(At), Aim.Points, Length(Aim.Points));
  for Key in Edges do
  begin
    Node := Pattern.FindNode(Key);
    if not Node.HasResult then
      Continue;
    Line := EdgePolyline(TEdgeObject(Node), GHOST_TOLERANCE);
    for Index := 0 to High(Line) do
      Line[Index] := Map.Apply(Line[Index]);
    Insert(Line, Aim.Lines, Length(Aim.Lines));
  end;
end;

// Degrees from First to Second, from -180 up to 180
function TurnBetween(First, Second: double): double;
begin
  Result := NormalizeAngle(Second - First);
  if Result > 180 then
    Result := Result - 360;
end;

function NameIsPlain(Pattern: TPattern; const Key: string): boolean;
var
  Node: TEvalNode;
begin
  Node := Pattern.FindNode(Key);
  Result := (Node is TDraftObject) and IsValidName(TDraftObject(Node).Name);
end;

function DisplayNameOf(Pattern: TPattern; const Key: string): string;
begin
  Result := Pattern.FindNode(Key).DisplayName;
end;

// Whether Node reads the transform Exclude, being one of its copies or
// following one; nothing does when Exclude is nil
function FollowsTransform(Pattern: TPattern; Node, Exclude: TEvalNode): boolean;
begin
  Result := Assigned(Exclude) and Assigned(Node) and Pattern.Reaches(Node, Exclude);
end;

// The turn nearest Raw, within Reach degrees, that puts a copied point on the
// line from the pivot to another point, or a copied straight edge along
// another straight edge. What follows Exclude, a transform being dragged, is
// left out.
function SnapTurn(Pattern: TPattern; const Sources: TStringArray; const PivotKey: string; const Pivot: TVec2;
  Raw, Reach: double; Exclude: TEvalNode): TTurnSnap;
var
  Points, Edges: TStringArray;
  Key: string;
  Index: integer;
  Moved, Other: TEvalNode;
  From, Onto: TVec2;
  Candidate, Gap, Turn: double;
  Half: integer;

  procedure Consider(ACandidate: double; const AMoved, ATarget: string; AOnLine: boolean; const AAt: TVec2);
  begin
    Gap := Abs(TurnBetween(Raw, ACandidate));
    // A tie goes to what came first: a point before an edge
    if (Gap <= Reach) and (not Result.Found or (Gap < Result.Gap - TIE_MARGIN)) then
    begin
      Result.Found := True;
      Result.Gap := Gap;
      Result.Angle := TurnBetween(0, ACandidate);
      Result.Moved := AMoved;
      Result.Target := ATarget;
      Result.OnLine := AOnLine;
      Result.At := AAt;
    end;
  end;

begin
  Result := Default(TTurnSnap);
  SourceParts(Pattern, Sources, Points, Edges);
  for Key in Points do
  begin
    if (Key = PivotKey) or not PointPlace(Pattern, Key, From) or PointsNear(From, Pivot) then
      Continue;
    for Index := 0 to Pattern.ObjectCount - 1 do
    begin
      Other := Pattern.Objects[Index];
      if not (Other is TPointObject) or not Other.HasResult or (Other.Key = PivotKey) or (IndexStr(Other.Key, Points) >= 0) or
        not Pattern.IsActive(TDraftObject(Other)) or FollowsTransform(Pattern, Other, Exclude) then
        Continue;
      Onto := TPointObject(Other).Position;
      if PointsNear(Onto, Pivot) then
        Continue;
      Candidate := AngleBetween(Pivot, Onto) - AngleBetween(Pivot, From);
      Consider(Candidate, Key, Other.Key, True, Onto);
    end;
  end;
  for Key in Edges do
  begin
    Moved := Pattern.FindNode(Key);
    if not TEdgeObject(Moved).IsStraight or not Moved.HasResult or (TEdgeObject(Moved).Length <= 0) then
      Continue;
    Turn := AngleBetween(TEdgeObject(Moved).PointAtLength(0), TEdgeObject(Moved).PointAtLength(TEdgeObject(Moved).Length));
    for Index := 0 to Pattern.ObjectCount - 1 do
    begin
      Other := Pattern.Objects[Index];
      if not (Other is TEdgeObject) or (IndexStr(Other.Key, Edges) >= 0) or not TEdgeObject(Other).IsStraight or not
        Other.HasResult or (TEdgeObject(Other).Length <= 0) or not Pattern.IsActive(TDraftObject(Other)) or
        FollowsTransform(Pattern, Other, Exclude) then
        Continue;
      for Half := 0 to 1 do
        Consider(AngleBetween(TEdgeObject(Other).PointAtLength(0), TEdgeObject(Other).PointAtLength(TEdgeObject(Other).Length)) +
          180 * Half - Turn, Key, Other.Key, False, TEdgeObject(Other).PointAtLength(TEdgeObject(Other).Length / 2));
    end;
  end;
end;

// The turn for a raw one, the pointer being Reach mm from the pivot: snapped
// as SnapTurn finds, else to whole degrees or steps of 15, or as it is with
// NoSnap. Returns it as formula text.
function TurnText(Pattern: TPattern; const Sources: TStringArray; const PivotKey: string; const Pivot: TVec2;
  Raw, Reach, Radius: double; NoSnap, Coarse: boolean; Exclude: TEvalNode; out Snap: TTurnSnap): string;
var
  Angle, Step: double;
begin
  Raw := TurnBetween(0, Raw);
  Snap := Default(TTurnSnap);
  if not NoSnap and (Reach > Radius) then
    Snap := SnapTurn(Pattern, Sources, PivotKey, Pivot, Raw, RadToDeg(Radius / Reach), Exclude);
  if Snap.Found then
    Angle := Snap.Angle
  else if NoSnap then
    Angle := Raw
  else
  begin
    Step := FINE_TURN_STEP;
    if Coarse then
      Step := COARSE_TURN_STEP;
    Angle := Round(Raw / Step) * Step;
  end;
  if NoSnap then
    Result := RoundedText(Angle, FREE_TURN_DECIMALS)
  else
    Result := RoundedText(Angle, DRAG_ANGLE_DECIMALS);
end;

// Marks where a turn snapped and says so, with the formats for placing or
// for dragging; Title, for dragging, is the transform's name
procedure DescribeTurn(Pattern: TPattern; const Snap: TTurnSnap; const AngleText: string; Dragging: boolean; const Title: string;
  var Aim: TTransformAim);
begin
  if not Snap.Found then
  begin
    if Dragging then
      Aim.Message := Format(rsDragTurn, [Title, AngleText])
    else
      Aim.Message := Format(rsPlaceTurn, [AngleText]);
    Exit;
  end;
  Aim.HasMark := True;
  Aim.Mark := Snap.At;
  Insert([Snap.Moved, Snap.Target], Aim.Keys, Length(Aim.Keys));
  if Dragging and Snap.OnLine then
    Aim.Message := Format(rsDragTurnOnto, [Title, AngleText, DisplayNameOf(Pattern, Snap.Moved), DisplayNameOf(Pattern, Snap.Target)])
  else if Dragging then
    Aim.Message := Format(rsDragTurnAlong, [Title, AngleText, DisplayNameOf(Pattern, Snap.Moved), DisplayNameOf(Pattern, Snap.Target)])
  else if Snap.OnLine then
    Aim.Message := Format(rsPlaceTurnOnto, [AngleText, DisplayNameOf(Pattern, Snap.Moved), DisplayNameOf(Pattern, Snap.Target)])
  else
    Aim.Message := Format(rsPlaceTurnAlong, [AngleText, DisplayNameOf(Pattern, Snap.Moved), DisplayNameOf(Pattern, Snap.Target)]);
end;

procedure AimRotate(Pattern: TPattern; const Place: TTransformPlace; const At: TVec2; Radius: double; NoSnap, Coarse: boolean;
  var Aim: TTransformAim);
var
  Pivot, Centre: TVec2;
  Bounds: TRect2;
  Raw: double;
  Snap: TTurnSnap;
  AngleText: string;
  Point: TPointObject;
begin
  if Place.PointKey = '' then
  begin
    Aim.Message := rsPlacePickPivot;
    Point := PointAt(Pattern, At, Radius);
    if Assigned(Point) then
    begin
      Aim.HasMark := True;
      Aim.Mark := Point.Position;
    end;
    Exit;
  end;
  if not PointPlace(Pattern, Place.PointKey, Pivot) then
    Exit;
  Aim.Keys := [Place.PointKey];
  Centre := Pivot;
  if ObjectsBounds(Pattern, Place.Sources, Bounds) then
    Centre := Vec2((Bounds.MinX + Bounds.MaxX) / 2, (Bounds.MinY + Bounds.MaxY) / 2);
  Raw := 0;
  if Distance(Pivot, At) > MIN_TURN_REACH then
  begin
    Raw := AngleBetween(Pivot, At);
    if not PointsNear(Pivot, Centre) then
      Raw := Raw - AngleBetween(Pivot, Centre);
  end;
  AngleText := TurnText(Pattern, Place.Sources, Place.PointKey, Pivot, Raw, Distance(Pivot, At), Radius, NoSnap, Coarse, nil, Snap);
  Aim.Spec.Kind := tkRotate;
  Aim.Spec.Sources := Place.Sources;
  Aim.Spec.Pivot := Place.PointKey;
  Aim.Spec.Angle := AngleText;
  Aim.Ready := True;
  GhostOf(Pattern, Place.Sources, AffineTurnAbout(Pivot, TextValue(AngleText)), Aim);
  DescribeTurn(Pattern, Snap, AngleText, False, '', Aim);
end;

// Where the pointer goes for Move: a point, an edge or a crossing near it
function MoveSnap(Pattern: TPattern; const At: TVec2; Radius: double; NoSnap: boolean): TSnap;
begin
  if NoSnap then
  begin
    Result := Default(TSnap);
    Result.Position := At;
  end
  else
    Result := FindSnap(Pattern, At, Radius);
end;

procedure AimMove(Pattern: TPattern; const Place: TTransformPlace; const At: TVec2; Radius: double; NoSnap: boolean;
  var Aim: TTransformAim);
var
  Snap: TSnap;
  Offset: TVec2;
begin
  Snap := MoveSnap(Pattern, At, Radius, NoSnap);
  if Snap.Kind <> snFree then
  begin
    Aim.HasMark := True;
    Aim.Mark := Snap.Position;
  end;
  if not Place.HasBase then
  begin
    Aim.Message := rsPlacePickBase;
    if Snap.Kind = snPoint then
      Aim.Keys := [Snap.PointKey];
    Exit;
  end;
  Aim.Spec.Kind := tkMove;
  Aim.Spec.Sources := Place.Sources;
  Aim.Ready := True;
  if Place.BaseKey <> '' then
    Aim.Keys := [Place.BaseKey];
  if Distance(At, Place.Base) <= Radius then
  begin
    // Beside the sources, as Move Copy put them before #49
    Aim.Spec.DX := MoveAsideText(Pattern, Place.Sources);
    Aim.Spec.DY := '0';
    Aim.Message := rsPlaceMoveAside;
    Aim.HasMark := False;
    Offset := Vec2(TextValue(Aim.Spec.DX) * MILLIMETRES_PER_UNIT[Pattern.Units], 0);
  end
  else
  begin
    Offset := Snap.Position - Place.Base;
    if (Snap.Kind = snPoint) and (Place.BaseKey <> '') and (Snap.PointKey <> Place.BaseKey) and
      NameIsPlain(Pattern, Snap.PointKey) and NameIsPlain(Pattern, Place.BaseKey) then
    begin
      // They follow the two points
      Aim.Spec.DX := Format('%s.x - %s.x', [DisplayNameOf(Pattern, Snap.PointKey), DisplayNameOf(Pattern, Place.BaseKey)]);
      Aim.Spec.DY := Format('%s.y - %s.y', [DisplayNameOf(Pattern, Snap.PointKey), DisplayNameOf(Pattern, Place.BaseKey)]);
      Insert(Snap.PointKey, Aim.Keys, Length(Aim.Keys));
      Aim.Message := Format(rsPlaceMoveOnto, [DisplayNameOf(Pattern, Place.BaseKey), DisplayNameOf(Pattern, Snap.PointKey)]);
    end
    else
    begin
      Aim.Spec.DX := RoundLengthFormulaText(Offset.X, Pattern.Units);
      Aim.Spec.DY := RoundLengthFormulaText(Offset.Y, Pattern.Units);
      Offset := Vec2(TextValue(Aim.Spec.DX), TextValue(Aim.Spec.DY)) * MILLIMETRES_PER_UNIT[Pattern.Units];
      Aim.Message := Format(rsPlaceMove, [LengthWithUnit(Offset.X, Pattern.Units), LengthWithUnit(Offset.Y, Pattern.Units)]);
    end;
  end;
  GhostOf(Pattern, Place.Sources, AffineShift(Offset), Aim);
end;

// A straight edge to mirror in, near At
function AxisEdgeAt(Pattern: TPattern; const At: TVec2; Radius: double): TEdgeObject;
begin
  Result := EdgeAt(Pattern, At, Radius);
  if Assigned(Result) and (not Result.IsStraight or not Result.HasResult or (Result.Length <= 0)) then
    Result := nil;
end;

procedure AimMirror(Pattern: TPattern; const Place: TTransformPlace; const At: TVec2; Radius: double; var Aim: TTransformAim);
var
  First, Second: TVec2;
  Point: TPointObject;
  Edge: TEdgeObject;
begin
  Point := PointAt(Pattern, At, Radius);
  if Assigned(Point) and (Point.Key = Place.PointKey) then
    Point := nil;
  Aim.Spec.Kind := tkMirror;
  Aim.Spec.Sources := Place.Sources;
  if Place.PointKey = '' then
  begin
    Aim.Message := rsPlacePickAxis;
    if Assigned(Point) then
    begin
      Aim.HasMark := True;
      Aim.Mark := Point.Position;
      Aim.Keys := [Point.Key];
      Exit;
    end;
    Edge := AxisEdgeAt(Pattern, At, Radius);
    if not Assigned(Edge) then
      Exit;
    Aim.Spec.AxisEdge := Edge.Key;
    Aim.Ready := True;
    Aim.Keys := [Edge.Key];
    Aim.Message := Format(rsPlaceMirrorIn, [Edge.DisplayName]);
    GhostOf(Pattern, Place.Sources, AffineReflect(Edge.PointAtLength(0), Edge.PointAtLength(Edge.Length)), Aim);
    Exit;
  end;
  if not PointPlace(Pattern, Place.PointKey, First) then
    Exit;
  Aim.Keys := [Place.PointKey];
  Aim.Message := rsPlacePickSecond;
  Second := At;
  if Assigned(Point) then
  begin
    Second := Point.Position;
    Aim.Spec.AxisA := Place.PointKey;
    Aim.Spec.AxisB := Point.Key;
    Aim.Ready := True;
    Aim.HasMark := True;
    Aim.Mark := Second;
    Insert(Point.Key, Aim.Keys, Length(Aim.Keys));
    Aim.Message := Format(rsPlaceMirrorIn, [DisplayNameOf(Pattern, Place.PointKey) + ', ' + Point.DisplayName]);
  end;
  if not PointsNear(First, Second) then
    GhostOf(Pattern, Place.Sources, AffineReflect(First, Second), Aim);
end;

function TransformAim(Pattern: TPattern; const Place: TTransformPlace; const At: TVec2; Radius: double;
  NoSnap, Coarse: boolean): TTransformAim;
begin
  Result := Default(TTransformAim);
  case Place.Kind of
    tkRotate: AimRotate(Pattern, Place, At, Radius, NoSnap, Coarse, Result);
    tkMirror: AimMirror(Pattern, Place, At, Radius, Result);
    else
      AimMove(Pattern, Place, At, Radius, NoSnap, Result);
  end;
end;

function TransformClick(Document: TPatternDocument; var Place: TTransformPlace; const At: TVec2; Radius: double;
  NoSnap, Coarse: boolean; out Edit: TSelectionEdit; out Message: string): TTransformClickResult;
var
  Pattern: TPattern;
  Aim: TTransformAim;
  Point: TPointObject;
  Snap: TSnap;
begin
  Edit := Default(TSelectionEdit);
  Pattern := Document.Pattern;
  Aim := TransformAim(Pattern, Place, At, Radius, NoSnap, Coarse);
  if Aim.Ready then
  begin
    Edit := AddTransform(Document, Aim.Spec);
    Message := Edit.Message;
    Exit(tcMade);
  end;
  Result := tcMissed;
  Message := Aim.Message;
  case Place.Kind of
    tkRotate, tkMirror:
    begin
      Point := PointAt(Pattern, At, Radius);
      if Assigned(Point) and (Point.Key <> Place.PointKey) and (Place.PointKey = '') then
      begin
        Place.PointKey := Point.Key;
        Message := TransformAim(Pattern, Place, Point.Position, Radius, NoSnap, Coarse).Message;
        Exit(tcPicked);
      end;
      if Place.Kind = tkRotate then
        Message := rsPlaceNotAPoint
      else if Place.PointKey = '' then
        Message := rsPlaceNotAnAxis
      else
        Message := rsPlaceNotAPoint;
    end;
    tkMove:
    begin
      Snap := MoveSnap(Pattern, At, Radius, NoSnap);
      Place.HasBase := True;
      Place.Base := Snap.Position;
      Place.BaseKey := '';
      if Snap.Kind = snPoint then
        Place.BaseKey := Snap.PointKey;
      Message := TransformAim(Pattern, Place, At, Radius, NoSnap, Coarse).Message;
      Result := tcPicked;
    end;
  end;
end;

{ Dragging a copy }

// Where the transform takes the origin, or the pivot of a Move that turns:
// its offset either way, as Map is the offset after any turn
function MoveOffset(Pattern: TPattern; Transform: TTransformObject): TVec2;
var
  Pivot: TVec2;
begin
  if (Transform.PivotKey <> '') and PointPlace(Pattern, Transform.PivotKey, Pivot) then
    Result := Transform.Map.Apply(Pivot) - Pivot
  else
    Result := Transform.Map.Apply(Vec2(0, 0));
end;

// The fields a drag of the transform sets
function DragFieldNames(Transform: TTransformObject): TStringArray;
begin
  case Transform.Kind of
    tkRotate: Result := [FIELD_ANGLE];
    tkMirror: Result := [FIELD_ANGLE];
    else
      if Transform.Polar then
        Result := [FIELD_LENGTH, FIELD_ANGLE]
      else
        Result := [FIELD_DX, FIELD_DY];
  end;
end;

function DraggedTransform(Pattern: TPattern; const Drag: TTransformDrag): TTransformObject;
var
  Node: TEvalNode;
begin
  Node := Pattern.FindNode(Drag.TransformKey);
  Result := nil;
  if Node is TTransformObject then
    Result := TTransformObject(Node);
end;

function StartTransformDrag(Pattern: TPattern; const CopyKey: string; const Press: TVec2; out Drag: TTransformDrag;
  out Message: string): boolean;
var
  Copied: TEvalNode;
  Transform: TTransformObject;
  FieldName: string;
begin
  Drag := Default(TTransformDrag);
  Message := '';
  Copied := Pattern.FindNode(CopyKey);
  Drag.TransformKey := CopyTransformKey(Copied);
  Transform := DraggedTransform(Pattern, Drag);
  if not Assigned(Transform) then
    Exit(False);
  if Pattern.IsLocked(Copied) or Pattern.IsLocked(Transform) then
  begin
    Message := Format(rsDragLocked, [Transform.DisplayName]);
    Exit(False);
  end;
  if (Transform.Kind = tkMirror) and ((Transform.AxisEdgeKey <> '') or (Transform.AxisBKey <> '')) then
  begin
    Message := Format(rsDragMirrorAxis, [Transform.DisplayName]);
    Exit(False);
  end;
  for FieldName in DragFieldNames(Transform) do
    if not Transform.Field(FieldName).IsLiteral then
    begin
      Message := Format(rsDragTransformField, [FieldName, Transform.DisplayName]);
      Exit(False);
    end;
  if not Transform.HasResult or not Copied.HasResult then
  begin
    Message := Format(rsDragTransformFails, [Transform.DisplayName]);
    Exit(False);
  end;
  Drag.CopyKey := CopyKey;
  Drag.Press := Press;
  Drag.Grab := Press;
  if Copied is TPointCopy then
  begin
    Drag.SourceKey := TPointCopy(Copied).Source;
    Drag.Grab := TPointCopy(Copied).Position;
  end;
  Result := True;
end;

// The turn between where the press was and where the pointer is, seen from
// Centre; none when either is on it
function TurnSincePress(const Drag: TTransformDrag; const Centre, At: TVec2): double;
begin
  Result := 0;
  if (Distance(Centre, Drag.Press) > MIN_TURN_REACH) and (Distance(Centre, At) > MIN_TURN_REACH) then
    Result := TurnBetween(AngleBetween(Centre, Drag.Press), AngleBetween(Centre, At));
end;

procedure DragRotate(Pattern: TPattern; Transform: TTransformObject; const Drag: TTransformDrag; const At: TVec2;
  Radius: double; NoSnap, Coarse: boolean; var Aim: TTransformAim);
var
  Pivot: TVec2;
  Current: double;
  Snap: TTurnSnap;
  AngleText: string;
begin
  if not PointPlace(Pattern, Transform.PivotKey, Pivot) then
    Exit;
  Aim.Keys := [Transform.PivotKey];
  Current := AngleBetween(Pivot, Transform.Map.Apply(PolarPoint(Pivot, 1, 0)));
  AngleText := TurnText(Pattern, Transform.Sources, Transform.PivotKey, Pivot, Current + TurnSincePress(Drag, Pivot, At),
    Distance(Pivot, At), Radius, NoSnap, Coarse, Transform, Snap);
  Aim.Spec.Angle := AngleText;
  Aim.Ready := True;
  GhostOf(Pattern, Transform.Sources, AffineTurnAbout(Pivot, TextValue(AngleText)), Aim);
  DescribeTurn(Pattern, Snap, AngleText, True, Transform.DisplayName, Aim);
end;

// Where the dragged spot snaps, but not to what follows the transform, which
// moves with it
function DragMoveSnap(Pattern: TPattern; Transform: TTransformObject; const At: TVec2; Radius: double; NoSnap: boolean): TSnap;

  function Follows(const Key: string): boolean;
  begin
    Result := (Key <> '') and FollowsTransform(Pattern, Pattern.FindNode(Key), Transform);
  end;

begin
  Result := MoveSnap(Pattern, At, Radius, NoSnap);
  if Follows(Result.PointKey) or Follows(Result.EdgeKey) or Follows(Result.OtherEdgeKey) then
  begin
    Result := Default(TSnap);
    Result.Position := At;
  end;
end;

procedure DragMove(Pattern: TPattern; Transform: TTransformObject; const Drag: TTransformDrag; const At: TVec2;
  Radius: double; NoSnap: boolean; var Aim: TTransformAim);
var
  Snap: TSnap;
  Offset, Moved: TVec2;
  Rest: TAffine2;
  Units: TMeasureUnit;
begin
  Units := Pattern.Units;
  Snap := DragMoveSnap(Pattern, Transform, Drag.Grab + (At - Drag.Press), Radius, NoSnap);
  if Snap.Kind <> snFree then
  begin
    Aim.HasMark := True;
    Aim.Mark := Snap.Position;
  end;
  Offset := MoveOffset(Pattern, Transform);
  // The turn of a Move that has one, which the offset follows
  Rest := AffineThen(AffineShift(-Offset), Transform.Map);
  Moved := Offset + (Snap.Position - Drag.Grab);
  Aim.Ready := True;
  if (Snap.Kind = snPoint) and not Transform.Polar and (Transform.PivotKey = '') and (Drag.SourceKey <> '') and
    (Snap.PointKey <> Drag.SourceKey) and NameIsPlain(Pattern, Snap.PointKey) and NameIsPlain(Pattern, Drag.SourceKey) then
  begin
    // The copy stays on the point, as placing it there does
    Aim.Spec.DX := Format('%s.x - %s.x', [DisplayNameOf(Pattern, Snap.PointKey), DisplayNameOf(Pattern, Drag.SourceKey)]);
    Aim.Spec.DY := Format('%s.y - %s.y', [DisplayNameOf(Pattern, Snap.PointKey), DisplayNameOf(Pattern, Drag.SourceKey)]);
    Aim.Keys := [Drag.SourceKey, Snap.PointKey];
    Aim.Message := Format(rsDragMoveOnto, [Transform.DisplayName, DisplayNameOf(Pattern, Drag.CopyKey),
      DisplayNameOf(Pattern, Snap.PointKey)]);
  end
  else if Transform.Polar then
  begin
    Aim.Spec.Length := RoundLengthFormulaText(Moved.Length, Units);
    Aim.Spec.Angle := RoundedText(TurnBetween(0, AngleBetween(Vec2(0, 0), Moved)), DRAG_ANGLE_DECIMALS);
    Moved := PolarPoint(Vec2(0, 0), TextValue(Aim.Spec.Length) * MILLIMETRES_PER_UNIT[Units], TextValue(Aim.Spec.Angle));
    Aim.Message := Format(rsDragMove, [Transform.DisplayName, LengthWithUnit(Moved.X, Units), LengthWithUnit(Moved.Y, Units)]);
  end
  else
  begin
    Aim.Spec.DX := RoundLengthFormulaText(Moved.X, Units);
    Aim.Spec.DY := RoundLengthFormulaText(Moved.Y, Units);
    Moved := Vec2(TextValue(Aim.Spec.DX), TextValue(Aim.Spec.DY)) * MILLIMETRES_PER_UNIT[Units];
    Aim.Message := Format(rsDragMove, [Transform.DisplayName, LengthWithUnit(Moved.X, Units), LengthWithUnit(Moved.Y, Units)]);
  end;
  GhostOf(Pattern, Transform.Sources, AffineThen(AffineShift(Moved), Rest), Aim);
end;

// A mirror in a line through a point at an angle: the line turns half as far
// as the pointer, as the copies turn twice as far as the line
procedure DragMirror(Pattern: TPattern; Transform: TTransformObject; const Drag: TTransformDrag; const At: TVec2;
  NoSnap, Coarse: boolean; var Aim: TTransformAim);
var
  First: TVec2;
  Raw, Angle, Step: double;
begin
  if not PointPlace(Pattern, Transform.AxisAKey, First) then
    Exit;
  Aim.Keys := [Transform.AxisAKey];
  Raw := AngleBetween(First, Transform.Map.Apply(PolarPoint(First, 1, 0))) / 2 + TurnSincePress(Drag, First, At) / 2;
  Raw := TurnBetween(0, Raw);
  if NoSnap then
    Aim.Spec.Angle := RoundedText(Raw, FREE_TURN_DECIMALS)
  else
  begin
    Step := FINE_TURN_STEP;
    if Coarse then
      Step := COARSE_TURN_STEP;
    Angle := Round(Raw / Step) * Step;
    Aim.Spec.Angle := RoundedText(Angle, DRAG_ANGLE_DECIMALS);
  end;
  Aim.Ready := True;
  GhostOf(Pattern, Transform.Sources, AffineReflect(First, PolarPoint(First, 1, TextValue(Aim.Spec.Angle))), Aim);
  Aim.Message := Format(rsDragMirror, [Transform.DisplayName, Aim.Spec.Angle]);
end;

function TransformDragAim(Pattern: TPattern; const Drag: TTransformDrag; const At: TVec2; Radius: double;
  NoSnap, Coarse: boolean): TTransformAim;
var
  Transform: TTransformObject;
begin
  Result := Default(TTransformAim);
  Transform := DraggedTransform(Pattern, Drag);
  if not Assigned(Transform) then
    Exit;
  Result.Spec.Kind := Transform.Kind;
  Result.Spec.Sources := Transform.Sources;
  Result.Spec.Polar := Transform.Polar;
  case Transform.Kind of
    tkRotate: DragRotate(Pattern, Transform, Drag, At, Radius, NoSnap, Coarse, Result);
    tkMirror: DragMirror(Pattern, Transform, Drag, At, NoSnap, Coarse, Result);
    else
      DragMove(Pattern, Transform, Drag, At, Radius, NoSnap, Result);
  end;
end;

function TransformDragDrop(Document: TPatternDocument; const Drag: TTransformDrag; const At: TVec2; Radius: double;
  NoSnap, Coarse: boolean): TSelectionEdit;
var
  Pattern: TPattern;
  Transform: TTransformObject;
  Aim: TTransformAim;
  Names, Texts: TStringArray;
  Index: integer;
  Done: boolean;
  Reason: string;
begin
  Result := Default(TSelectionEdit);
  Pattern := Document.Pattern;
  Transform := DraggedTransform(Pattern, Drag);
  if not Assigned(Transform) then
    Exit;
  Aim := TransformDragAim(Pattern, Drag, At, Radius, NoSnap, Coarse);
  if not Aim.Ready then
    Exit;
  Names := DragFieldNames(Transform);
  case Transform.Kind of
    tkRotate, tkMirror: Texts := [Aim.Spec.Angle];
    else
      if Transform.Polar then
        Texts := [Aim.Spec.Length, Aim.Spec.Angle]
      else
        Texts := [Aim.Spec.DX, Aim.Spec.DY];
  end;
  Document.BeginChange(Format(rsDragTransformStep, [Transform.DisplayName]));
  Done := True;
  for Index := 0 to High(Names) do
    if Done and not Pattern.SetFormula(Transform, Names[Index], Texts[Index]) then
      Done := False;
  Reason := Pattern.LastError;
  Result.Done := Document.Commit(Done);
  if Document.ChangeRefused then
    Reason := Pattern.LastError;
  if not Result.Done and not Done then
    Result.Message := Reason;
end;

end.
