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

// Tools > Convert Pattern Units, for the desktop's box (Sloper.UI.ConvertUnits)
// and the web editor's: the numbers the formulas leave open, each a row the
// user marks as a length or a number, what the marks settle in the other
// rows, and the conversion as one undo step.
unit Sloper.Editor.UnitChoice;

{$mode ObjFPC}{$H+}

interface

uses
  SysUtils, Sloper.Core.Units, Sloper.Core.Pattern, Sloper.Core.UnitConvert, Sloper.Document.PatternDocument,
  Sloper.Editor.SelectionEdits;

type
  // A row's role: still open, or a length or a plain number
  TConvertRole = (crOpen, crLength, crNumber);

  // A number the formulas alone leave open
  TConvertRow = record
    Number: TUnitNumber;
    // Its object, field and formula, the number in «»
    Caption: string;
    Role: TConvertRole;
    // Marked by the user, not settled by the other marks
    ByHand: boolean;
  end;
  TConvertRowArray = array of TConvertRow;
  TMeasureUnitArray = array of TMeasureUnit;

  TConvertPlan = record
    Rows: TConvertRowArray;
    // Fields whose formula has an error, left as they are
    Skipped: integer;
    // Every number settled, so Convert can go
    Ready: boolean;
  end;

const
  // As the API names them
  CONVERT_ROLE_NAMES: array[TConvertRole] of string = ('open', 'length', 'number');

// The numbers the formulas leave open, each with its role as Marks settle it
function PlanConversion(Pattern: TPattern; const Marks: TUnitMarkArray): TConvertPlan;
// The units the pattern can be converted to, in order
function ConvertTargets(Pattern: TPattern): TMeasureUnitArray;
// Converts the pattern to ToUnits with Marks deciding the open numbers, as one
// undo step that may rewrite locked objects too; refused while a number is open
function ConvertUnitsStep(Document: TPatternDocument; ToUnits: TMeasureUnit; const Marks: TUnitMarkArray): TSelectionEdit;
// What the box says first, with the pattern's unit
function ConvertFromText(Pattern: TPattern): string;
// What the box says over the rows
function ConvertRowsText(const Plan: TConvertPlan): string;

resourcestring
  rsConvertTitle = 'Convert Pattern Units';
  rsConvertMenu = 'Convert Pattern Units…';
  rsConvertHint = 'Rewrite the pattern''s lengths in millimetres, centimetres or inches';
  rsConvertFrom = 'The pattern is in %s. Convert it to:';
  rsConvertIntro = 'Only lengths are rewritten; counts, ratios, angles and numbers written with a unit stay as they are.';
  rsConvertNothingOpen = 'Every number''s role is settled by where it is used.';
  rsConvertOpen = 'These numbers could be a length or a plain number. Choose for each:';
  rsConvertSkipped = 'Formulas with errors are left as they are: %d.';
  rsConvertRow = '%s, %s: %s';
  rsConvertChoose = 'Choose...';
  rsConvertLength = 'Length';
  rsConvertNumber = 'Number';
  rsConvertButton = 'Convert';
  rsConvertMillimetres = 'Millimetres (mm)';
  rsConvertCentimetres = 'Centimetres (cm)';
  rsConvertInches = 'Inches (in)';
  rsConvertUnitsChange = 'Convert pattern units';
  rsConvertDone = 'Converted the pattern to %s';

const
  CONVERT_UNIT_CAPTIONS: array[TMeasureUnit] of string = (rsConvertMillimetres, rsConvertCentimetres, rsConvertInches);
  // A row's choices, in the order of TConvertRole
  CONVERT_ROLE_CAPTIONS: array[TConvertRole] of string = (rsConvertChoose, rsConvertLength, rsConvertNumber);

implementation

uses
  Sloper.Core.Evaluator, Sloper.Editor.ObjectList;

const
  NUMBER_OPEN = '«';
  NUMBER_CLOSE = '»';

function Refused(const Reason: string): TSelectionEdit;
begin
  Result := Default(TSelectionEdit);
  Result.Message := Reason;
end;

function RowCaption(Pattern: TPattern; const Number: TUnitNumber): string;
var
  Node: TEvalNode;
  Formula: string;
  At, Len: integer;
begin
  Node := Pattern.FindNode(Number.NodeKey);
  Formula := Node.Field(Number.FieldName).DisplayText(Pattern.Resolver);
  if Node.Field(Number.FieldName).DisplayTokenSpan(Pattern.Resolver, Number.Token, At, Len) then
  begin
    Insert(NUMBER_CLOSE, Formula, At + Len);
    Insert(NUMBER_OPEN, Formula, At);
  end;
  Result := Format(rsConvertRow, [Node.DisplayName, FieldCaption(Number.FieldName), Formula]);
end;

function SameNumber(const Number: TUnitNumber; const NodeKey, FieldName: string; Token: integer): boolean;
begin
  Result := (Number.NodeKey = NodeKey) and (Number.FieldName = FieldName) and (Number.Token = Token);
end;

function RoleOf(const Number: TUnitNumber): TConvertRole;
begin
  if not Number.Decided then
    Result := crOpen
  else if Number.Power = 1 then
    Result := crLength
  else
    Result := crNumber;
end;

function PlanConversion(Pattern: TPattern; const Marks: TUnitMarkArray): TConvertPlan;
var
  Unmarked: TUnitAnalysis;
  Numbers: TUnitNumberArray;
  Number, Found: TUnitNumber;
  Mark: TUnitMark;
  Row: TConvertRow;
begin
  Result := Default(TConvertPlan);
  // The rows are the numbers open without marks; the marks settle them and others
  Unmarked := AnalyseUnits(Pattern, nil);
  Result.Skipped := Length(Unmarked.Skipped);
  Numbers := AnalyseUnits(Pattern, Marks).Numbers;
  Result.Ready := UndecidedCount(Numbers) = 0;
  for Number in Unmarked.Numbers do
  begin
    if Number.Decided then
      Continue;
    Row := Default(TConvertRow);
    Row.Number := Number;
    Row.Caption := RowCaption(Pattern, Number);
    for Mark in Marks do
      if SameNumber(Number, Mark.NodeKey, Mark.FieldName, Mark.Token) then
        Row.ByHand := True;
    for Found in Numbers do
      if SameNumber(Found, Number.NodeKey, Number.FieldName, Number.Token) then
        Row.Role := RoleOf(Found);
    Insert(Row, Result.Rows, Length(Result.Rows));
  end;
end;

function ConvertTargets(Pattern: TPattern): TMeasureUnitArray;
var
  AUnit: TMeasureUnit;
begin
  Result := nil;
  for AUnit := Low(TMeasureUnit) to High(TMeasureUnit) do
    if AUnit <> Pattern.Units then
      Insert(AUnit, Result, Length(Result));
end;

function ConvertUnitsStep(Document: TPatternDocument; ToUnits: TMeasureUnit; const Marks: TUnitMarkArray): TSelectionEdit;
var
  Numbers: TUnitNumberArray;
  Err: string;
begin
  if ToUnits = Document.Pattern.Units then
    Exit(Refused(Format(rsConvertSameUnit, [MEASURE_UNIT_NAMES[ToUnits]])));
  Numbers := AnalyseUnits(Document.Pattern, Marks).Numbers;
  if UndecidedCount(Numbers) > 0 then
    Exit(Refused(Format(rsConvertUndecided, [UndecidedCount(Numbers)])));
  // Converting rewrites every formula, locked objects' too
  Document.BeginChange(rsConvertUnitsChange, False);
  if not ConvertPatternUnits(Document.Pattern, ToUnits, Numbers, Err) then
  begin
    Document.CancelChange;
    Exit(Refused(Err));
  end;
  Document.EndChange;
  Result := Default(TSelectionEdit);
  Result.Done := True;
  Result.Message := Format(rsConvertDone, [MEASURE_UNIT_NAMES[ToUnits]]);
end;

function ConvertFromText(Pattern: TPattern): string;
begin
  Result := Format(rsConvertFrom, [MEASURE_UNIT_NAMES[Pattern.Units]]);
end;

function ConvertRowsText(const Plan: TConvertPlan): string;
begin
  if Length(Plan.Rows) = 0 then
    Result := rsConvertNothingOpen
  else
    Result := rsConvertOpen;
end;

end.
