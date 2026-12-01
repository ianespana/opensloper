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

// What the delete box says when an object to be deleted is in use: what goes
// and what stays when its users are deleted too, and when they are detached.
// No LCL dependency.
unit Sloper.Editor.DeleteChoice;

{$mode ObjFPC}{$H+}

interface

uses
  SysUtils, Sloper.Core.DeleteInUse, Sloper.Core.Pattern;

type
  TDeleteOption = record
    // What happens besides the deletion, a line each
    Text: string;
    // Why it cannot be chosen, or ''
    Refusal: string;
  end;

  TDeleteChoice = record
    // Nothing to choose when False: deleting goes ahead, or says why not
    InUse: boolean;
    Question: string;
    DeleteAll, Detach: TDeleteOption;
  end;

// What deleting Keys deletes: a repeat stands for its points. Keys that are
// gone are left out.
function DeletedKeys(Pattern: TPattern; const Keys: TStringArray): TStringArray;
function DeleteChoice(Pattern: TPattern; const Keys: TStringArray): TDeleteChoice;

resourcestring
  rsDeleteTitle = 'Delete';
  rsDeleteQuestion = 'Other objects use %s.';
  rsDeleteAll = 'Delete All';
  rsDeleteDetach = 'Detach';
  rsDeleteCancel = 'Cancel';
  rsDeleteAlso = 'Also deletes: %s.';
  rsDeleteKeeps = 'Keeps in place: %s.';
  rsDeleteMore = '%s and %d more';

implementation

uses
  StrUtils, Sloper.Core.Draft, Sloper.Core.Evaluator;

const
  // Names listed before the rest are only counted
  MAX_NAMES = 10;

function DeletedKeys(Pattern: TPattern; const Keys: TStringArray): TStringArray;
var
  Key: string;
  Node: TEvalNode;
begin
  Result := nil;
  for Key in Keys do
  begin
    Node := Pattern.FindNode(Key);
    if Node is TRepeatPoint then
      Node := TRepeatPoint(Node).Source;
    if Assigned(Node) and (IndexStr(Node.Key, Result) < 0) then
      Insert(Node.Key, Result, Length(Result));
  end;
end;

function Names(Pattern: TPattern; const Keys: TStringArray): string;
var
  Shown: TStringArray;
  Index: integer;
begin
  Shown := nil;
  for Index := 0 to High(Keys) do
    if Index < MAX_NAMES then
      Insert(Pattern.FindNode(Keys[Index]).DisplayName, Shown, Index);
  Result := string.Join(', ', Shown);
  if Length(Keys) > MAX_NAMES then
    Result := Format(rsDeleteMore, [Result, Length(Keys) - MAX_NAMES]);
end;

function OptionOf(Pattern: TPattern; const Plan: TDeletePlan): TDeleteOption;
var
  Lines: TStringArray;
begin
  Result.Refusal := Plan.Refusal;
  Result.Text := '';
  if Plan.Refusal <> '' then
    Exit;
  Lines := nil;
  if Length(Plan.AlsoDeleted) > 0 then
    Insert(Format(rsDeleteAlso, [Names(Pattern, Plan.AlsoDeleted)]), Lines, 0);
  if Length(Plan.Detached) > 0 then
    Insert(Format(rsDeleteKeeps, [Names(Pattern, Plan.Detached)]), Lines, Length(Lines));
  Result.Text := string.Join(LineEnding, Lines);
end;

function DeleteChoice(Pattern: TPattern; const Keys: TStringArray): TDeleteChoice;
var
  Wanted: TStringArray;
  Plan: TDeletePlan;
begin
  Result := Default(TDeleteChoice);
  Wanted := DeletedKeys(Pattern, Keys);
  if Length(Wanted) = 0 then
    Exit;
  Plan := PlanDelete(Pattern, Wanted, iuDelete);
  Result.InUse := Plan.InUse;
  if not Plan.InUse then
    Exit;
  Result.Question := Format(rsDeleteQuestion, [Names(Pattern, Wanted)]);
  Result.DeleteAll := OptionOf(Pattern, Plan);
  Result.Detach := OptionOf(Pattern, PlanDelete(Pattern, Wanted, iuDetach));
end;

end.
