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

// Makes a tour's calls through the Automation API, refusing every method the
// methods table does not mark TourAllowed, so a tour can only edit the
// pattern. Each call is one undo step labelled "Tour: ...". No LCL dependency.
unit Sloper.API.TourCaller;

{$mode ObjFPC}{$H+}

interface

uses
  fpjson, Sloper.Document.PatternDocument, Sloper.Editor.Tour;

type
  TApiTourCaller = class(TTourCaller)
  public
    function Call(Document: TPatternDocument; const Method: string; Params: TJSONObject;
      out ErrorMessage: string): boolean; override;
  end;

resourcestring
  rsTourChangePrefix = 'Tour: ';
  rsTourMethodRefused = 'A tour may not call %s';

implementation

uses
  SysUtils, Sloper.API.Methods, Sloper.API.Server;

function TApiTourCaller.Call(Document: TPatternDocument; const Method: string; Params: TJSONObject;
  out ErrorMessage: string): boolean;
var
  Info: TApiMethod;
  Server: TApiServer;
begin
  ErrorMessage := '';
  if not FindApiMethod(Method, Info) or not Info.TourAllowed then
  begin
    ErrorMessage := Format(rsTourMethodRefused, [Method]);
    Exit(False);
  end;
  Server := TApiServer.CreateFor(Document);
  try
    Server.ChangePrefix := rsTourChangePrefix;
    try
      Server.CallMethod(Method, Params).Free;
      Result := True;
    except
      on Failure: Exception do
      begin
        ErrorMessage := Failure.Message;
        Result := False;
      end;
    end;
  finally
    FreeAndNil(Server);
  end;
end;

end.
