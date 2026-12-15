# libPasYAML
libPasYAML is object pascal wrapper around [libyaml library](https://yaml.org/). Library for parsing and emitting YAML.



### Table of contents

* [Requirements](#requirements)
* [Installation](#installation)
* [Usage](#usage)
* [Testing](#testing)
* [Benchmarks](#benchmarks)
* [Bindings](#bindings)
* [Object wrapper](#object-wrapper)
  * [Usage example](#usage-example)
    * [Create and load YAML config](#create-and-load-yaml-config)
    * [Get value data](#get-value-data)
    * [Iterate through sequence value data](#iterate-through-sequence-value-data)
    * [Handle parse errors](#handle-parse-errors)
  * [Behavior](#behavior)



### Requirements

* [Free Pascal Compiler](http://freepascal.org)
* [Lazarus IDE](http://www.lazarus.freepascal.org/) (optional)
* [libyaml](https://github.com/yaml/libyaml) shared library (`libyaml.so`, `libyaml.dll` or `libyaml.dylib`)

Library is tested for
- FreePascal Compiler (3.2.0) and Lazarus IDE (2.0.10)
- FreePascal Compiler (3.2.2) and libyaml (0.2.5) on Arch Linux x86_64



### Installation

Get the sources and add the *source*, *pascalutils/source* and *libpasc-algorithms/source* directories to the *fpc.cfg* file or to the project search path.



### Usage

Clone the repository with its [pascalutils](https://github.com/isemenkov/pascalutils) and [libpasc-algorithms](https://github.com/isemenkov/libpasc-algorithms) submodules `git clone --recursive https://github.com/isemenkov/libpasyaml`.

Add the unit you want to use to the `uses` clause.



### Testing

A testing framework consists of the following ingredients:
1. Test runner project located in `unit-tests` directory.
2. Test cases (FPCUnit based) for main classes and regression tests.

Run the tests from the command line:

```
cd unit-tests
mkdir -p lib
fpc -gh -gl -Cr -Co -Ci -Ct -Fu../source -Fu../pascalutils/source -Fu../libpasc-algorithms/source -FUlib -FE. libpasyaml_testproject.lpr
./libpasyaml_testproject
```

or build `libpasyaml_testproject.lpi` with `lazbuild`. Add `-Fl<dir>` (`--opt=-Fl<dir>` for `lazbuild`) when libyaml is not installed in a system library directory. The runner is a console application, `--suite=TYamlRegressionTestCase` runs only the regression tests. With `-gh` the heaptrc unit prints the number of unfreed memory blocks after the run, it must be 0. Every test case also fails when a single test leaves heap memory allocated.

Memory allocated by libyaml itself is not seen by heaptrc. Build with `-dLSAN -k-llsan` to check it with LeakSanitizer, the runner exits with code 1 when it finds a leak.



### Benchmarks

```
cd benchmarks
mkdir -p lib
fpc -O3 -Fu../source -Fu../pascalutils/source -Fu../libpasc-algorithms/source -FUlib -FE. libpasyaml_benchmark.lpr
./libpasyaml_benchmark [scale]
```

Prints time, heap allocations per operation and heap bytes left allocated after each benchmark.



### Bindings

[libpasyaml.pas](https://github.com/isemenkov/libpasyaml/blob/master/source/libpasyaml.pas) file contains the libyaml translated headers to use this library is pascal programs. You can find C API documentation at [yaml.org website](https://yaml.org/).

Record layouts match libyaml 0.2.5 `yaml.h`, `size_t` fields are `SizeUInt`. Read and write handlers are plain `cdecl` functions.



### Object wrapper

[pasyaml.pas](https://github.com/isemenkov/libpasyaml/blob/master/source/pasyaml.pas) file contains the libyaml object wrapper.

#### Usage example

##### Create and load YAML config

```pascal
uses
  pasyaml;
  
const
  config : string = ''                                            +
    'person:'                                                     + sLineBreak +
    '  name: &val "mike"'                                         + sLineBreak +
    '  occupation: ''programmer'' '                               + sLineBreak +
    '  age: 23'                                                   + sLineBreak +
    '  gpa: 3.5'                                                  + sLineBreak +
    '  fav_num: 1e+10'                                            + sLineBreak +
    '  male: true'                                                + sLineBreak +
    '  birthday: 1994-02-06 14:33:22'                             + sLineBreak +
    '  flaws: null'                                               + sLineBreak +
    '  hobbies:'                                                  + sLineBreak +
    '    - hiking'                                                + sLineBreak +
    '    - movies'                                                + sLineBreak +
    '    - riding bike'                                           + sLineBreak +
    '  movies: ["Dark Knight", "Good Will Hunting"]'              + sLineBreak +
    '  friends:'                                                  + sLineBreak +
    '    - name: "Steph"'                                         + sLineBreak +
    '      age: 22'                                               + sLineBreak +
    '    - {name: "Adam", age: 22}'                               + sLineBreak +
    '    - '                                                      + sLineBreak +
    '      name: "Joe"'                                           + sLineBreak +
    '      age: 23'                                               + sLineBreak +
    '  description: >'                                            + sLineBreak +
    '    Nulla consequat massa quis enim.'                        + sLineBreak +
    '    Donec pede justo, fringilla vel,'                        + sLineBreak +
    '    aliquet nec, vulputate eget, arcu.'                      + sLineBreak +
    '    In enim justo, rhoncus ut, imperdiet'                    + sLineBreak +
    '    a, venenatis vitae, justo'                               + sLineBreak +
    '  signature: |'                                              + sLineBreak +
    '    Mike'                                                    + sLineBreak +
    '    Girafee Academy'                                         + sLineBreak +
    '    email - mike@gmail.com'                                  + sLineBreak +
    '  id: *val';
var
  YamlFile : TYamlFile;

begin
  YamlFile := TYamlFile.Create;
  YamlFile.Parse(config);

  FreeAndNil(YamlFile);
```

##### Get value data

```pascal
  { You may use key path }
  Writeln(YamlFile.Value['person.name'].AsString);
  Writeln(YamlFile.Value['person.occupation'].AsString);
  Writeln(YamlFile.Value['person.age'].AsString);

  { Or single key }
  with YamlFile.Value['person'] do
  begin
    Writeln(Value['name'].AsString);
    Writeln(Value['occupation'].AsString);
    Writeln(Value['age'].AsInteger);
    Writeln(Value['gpa'].AsFloat);
    Writeln(Value['birthday'].AsDateTime);
    Writeln(Value['id'].AsString);
  end;
```

##### Iterate through sequence value data

```pascal
var
  Seq : TYamlFile.TOptionReader;

begin
  for Seq in Value['hobbies'].AsSequence do
  begin
    Writeln(Seq.AsString);
  end;
end;
```

Sequence items are also reachable by index in a key path, `YamlFile.Value['person.friends.1.name']`.

##### Handle parse errors

```pascal
try
  YamlFile.Parse('key: [1, 2');
except
  on E : EYamlParseError do
    Writeln(E.Message, ' ', E.Line, ':', E.Column);
end;
```

#### Behavior

* `Parse` loads the first document of the stream and replaces the previously parsed one. Invalid YAML raises `EYamlParseError` with a 1-based line and column, the file is empty after an error.
* Readers returned by `Value` and by sequence enumerators are owned by the `TYamlFile`. Do not free them, they are valid until the next `Parse` call or until the file is freed. Free an enumerator only when it is used outside a `for ... in` loop.
* A missing key returns an empty reader: `IsMap`, `IsSequence` and `IsScalar` are `False`, `AsString` is empty and `AsInteger`, `AsFloat` and `AsDateTime` raise `EConvertError`. `AsString` of a map or sequence is empty.
* A key path is split by the delimiter given to the constructor (`.` by default). A key that contains the delimiter is found as is, `Value['ntp.servers']`. An empty delimiter disables path splitting.
* Anchors and aliases work for scalars, sequences and maps, an alias shares the anchored element. Merge keys (`<<: *defaults`, `<<: [*a, *b]`) are supported, explicit keys win over merged ones. Only scalar mapping keys are supported. Duplicate keys keep the last value.
* `AsFloat` does not depend on the locale and accepts `.inf`, `-.inf` and `.nan`.
* `AsDateTime` accepts YAML timestamps: `2001-12-14`, `2001-12-14t21:59:43.10-05:00`, `2001-12-14 21:59:43.10 -5`. A timestamp with a time zone is converted to UTC.
* Nesting deeper than 512 levels raises `EYamlParseError`.

