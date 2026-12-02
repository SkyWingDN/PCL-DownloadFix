<#
    PCL 支持库安全修补（Patch I）—— minecraft2shell 漏洞防护
    ------------------------------------------------------------
    minecraft2shell（CVE 待分配）利用 Minecraft Java 版自带的
    lwjgl-freetype 3.4.1 / 3.4.3 中捆绑的 FreeType 2.14.3 的 hinting
    漏洞，服务器可通过资源包字体在客户端执行任意本机命令。
    Mojang 已发布修补后的支持库（FreeType 2.15.0）：
        org.lwjgl:lwjgl-freetype:3.4.1 -> 3.4.1-mojang-2.15.0.3
        org.lwjgl:lwjgl-freetype:3.4.3 -> 3.4.3-mojang-2.15.0
    （同时替换 classpath jar 与各 Windows natives 变体：natives-windows / x86 / arm64）

    本文件提供 Add-PclMc2ShellFix，在 PCL 的
    ModMinecraft.McLibListGetWithJson 返回支持库列表前原地修改
    freetype 条目，使 PCL 的下载补全、classpath 构造、Natives 解压
    全部自动使用修补后的支持库。修复逻辑与 HMCL 3.17.3 的
    NativePatcher / natives.json 一致。

    一般由 patcher\versions\*.ps1 在写完补丁后调用，无需手工执行。
#>

function Add-PclMc2ShellFix {
    param(
        [Parameter(Mandatory = $true)][Mono.Cecil.ModuleDefinition]$Module
    )
    $ErrorActionPreference = 'Stop'
    $BT = [char]96

    # ---------- 定位类型与方法 ----------
    $mcType = $null
    foreach ($t in $Module.Types) { if ($t.FullName -eq 'PCL.ModMinecraft') { $mcType = $t; break } }
    if ($null -eq $mcType) { throw 'Patch I: 未找到 PCL.ModMinecraft 类型' }

    $entryType = $null
    foreach ($t in $mcType.NestedTypes) { if ($t.Name -eq 'McLibEntry') { $entryType = $t; break } }
    if ($null -eq $entryType) { throw 'Patch I: 未找到 PCL.ModMinecraft/McLibEntry 类型' }

    $target = $null
    foreach ($m in $mcType.Methods) {
        if ($m.Name -eq 'McLibListGetWithJson' -and $m.Parameters.Count -eq 3) { $target = $m; break }
    }
    if ($null -eq $target) { throw 'Patch I: 未找到 ModMinecraft.McLibListGetWithJson(JObject, Boolean, String)' }
    foreach ($m in $mcType.Methods) { if ($m.Name -eq 'McLibFreetypeFix') { throw 'Patch I: 该文件已应用过本补丁（已存在 McLibFreetypeFix）' } }

    # ---------- 收集需要复用的类型与成员引用 ----------
    $listType = $null
    foreach ($v in $target.Body.Variables) {
        if ($v.VariableType.FullName -eq ('System.Collections.Generic.List' + $BT + '1<PCL.ModMinecraft/McLibEntry>')) { $listType = $v.VariableType; break }
    }
    if ($null -eq $listType) { throw 'Patch I: 未在目标方法中找到 List(Of McLibEntry) 局部变量' }

    $stringReplace = $null
    $stringEquals = $null
    $stringIsNullOrEmpty = $null
    $listCount = $null
    $listItem = $null
    foreach ($r in $Module.GetMemberReferences()) {
        if ($r.Name -eq 'Replace' -and $r.DeclaringType.FullName -eq 'System.String' -and $r.Parameters.Count -eq 2) {
            if ($r.Parameters[0].ParameterType.FullName -eq 'System.String' -and $r.Parameters[1].ParameterType.FullName -eq 'System.String') { $stringReplace = $r }
        } elseif ($r.Name -eq 'op_Equality' -and $r.DeclaringType.FullName -eq 'System.String' -and $r.Parameters.Count -eq 2) {
            $stringEquals = $r
        } elseif ($r.Name -eq 'IsNullOrEmpty' -and $r.DeclaringType.FullName -eq 'System.String' -and $r.Parameters.Count -eq 1) {
            $stringIsNullOrEmpty = $r
        }
    }
    foreach ($ins in $target.Body.Instructions) {
        if ($null -eq $ins.Operand) { continue }
        if (-not ($ins.Operand -is [Mono.Cecil.MethodReference])) { continue }
        $mr = $ins.Operand
        if ($mr.DeclaringType.FullName -ne $listType.FullName) { continue }
        if ($mr.Name -eq 'get_Count' -and $mr.Parameters.Count -eq 0) { $listCount = $mr }
        if ($mr.Name -eq 'get_Item' -and $mr.Parameters.Count -eq 1) { $listItem = $mr }
    }
    if ($null -eq $stringReplace) { throw 'Patch I: 缺少 String.Replace(String,String) 引用' }
    if ($null -eq $stringEquals) { throw 'Patch I: 缺少 String.op_Equality 引用' }
    if ($null -eq $stringIsNullOrEmpty) { throw 'Patch I: 缺少 String.IsNullOrEmpty 引用' }
    if ($null -eq $listCount) { throw 'Patch I: 缺少 List(Of McLibEntry).get_Count 引用' }
    if ($null -eq $listItem) { throw 'Patch I: 缺少 List(Of McLibEntry).get_Item 引用' }

    $fldOriginalName = $null
    $fldLocalPath = $null
    $fldSHA1 = $null
    $fldSize = $null
    $fldIsNatives = $null
    foreach ($f in $entryType.Fields) {
        switch ($f.Name) {
            'OriginalName' { $fldOriginalName = $f }
            'LocalPath' { $fldLocalPath = $f }
            'SHA1' { $fldSHA1 = $f }
            'Size' { $fldSize = $f }
            'IsNatives' { $fldIsNatives = $f }
        }
    }
    $getUrl = $null
    $setUrl = $null
    foreach ($m in $entryType.Methods) {
        if ($m.Name -eq 'get_Url' -and $m.Parameters.Count -eq 0) { $getUrl = $m }
        if ($m.Name -eq 'set_Url' -and $m.Parameters.Count -eq 1) { $setUrl = $m }
    }
    if ($null -eq $fldOriginalName -or $null -eq $fldLocalPath -or $null -eq $fldSHA1 -or $null -eq $fldSize -or $null -eq $fldIsNatives) {
        throw 'Patch I: McLibEntry 字段结构不符合预期'
    }
    if ($null -eq $getUrl -or $null -eq $setUrl) { throw 'Patch I: McLibEntry.Url 属性结构不符合预期' }

    # ---------- 创建 Helper 方法 McLibFreetypeFix(List(Of McLibEntry)) ----------
    # 注意：PowerShell 5.1 下对 ushort 底层的枚举直接 -bor 会抛 InvalidCastException，改为先转 Int32 再组合
    $attrs = [Mono.Cecil.MethodAttributes]([int][Mono.Cecil.MethodAttributes]::Public -bor [int][Mono.Cecil.MethodAttributes]::Static -bor [int][Mono.Cecil.MethodAttributes]::HideBySig)
    $helper = $null
    $helper = New-Object Mono.Cecil.MethodDefinition -ArgumentList @('McLibFreetypeFix', $attrs, $Module.TypeSystem.Void)
    $paramLibs = New-Object Mono.Cecil.ParameterDefinition -ArgumentList (, $listType)
    $paramLibs.Name = 'Libs'
    [void]$helper.Parameters.Add($paramLibs)
    [void]$mcType.Methods.Add($helper)

    $helper.Body = New-Object Mono.Cecil.Cil.MethodBody -ArgumentList (, $helper)
    $body = $helper.Body
    $body.MaxStackSize = 8
    $body.InitLocals = $true
    $vI = New-Object Mono.Cecil.Cil.VariableDefinition -ArgumentList (, $Module.TypeSystem.Int32)
    $vE = New-Object Mono.Cecil.Cil.VariableDefinition -ArgumentList (, $entryType)
    $vN = New-Object Mono.Cecil.Cil.VariableDefinition -ArgumentList (, $Module.TypeSystem.String)
    [void]$body.Variables.Add($vI)
    [void]$body.Variables.Add($vE)
    [void]$body.Variables.Add($vN)
    $il = $body.GetILProcessor()

    function New-Label { return [Mono.Cecil.Cil.Instruction]::Create([Mono.Cecil.Cil.OpCodes]::Nop) }

    # 生成一段“把条目版本号从 oldVer 替换为 newVer，并写入指定校验值”的 IL。
    # 结束时跳转到 Linc。
    function Add-PatchBlock([string]$oldVer, [string]$newVer, [string]$sha1, [long]$size) {
        $Lskip = New-Label
        # OriginalName
        $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldloc, $vE)
        $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldloc, $vN)
        $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldstr, $oldVer)
        $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldstr, $newVer)
        $il.Emit([Mono.Cecil.Cil.OpCodes]::Callvirt, $stringReplace)
        $il.Emit([Mono.Cecil.Cil.OpCodes]::Stfld, $fldOriginalName)
        # Url（可能为 Nothing，此时保留 Nothing，PCL 会按 LocalPath 反推官方地址）
        $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldloc, $vE)
        $il.Emit([Mono.Cecil.Cil.OpCodes]::Callvirt, $getUrl)
        $il.Emit([Mono.Cecil.Cil.OpCodes]::Call, $stringIsNullOrEmpty)
        $il.Emit([Mono.Cecil.Cil.OpCodes]::Brtrue, $Lskip)
        $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldloc, $vE)
        $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldloc, $vE)
        $il.Emit([Mono.Cecil.Cil.OpCodes]::Callvirt, $getUrl)
        $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldstr, $oldVer)
        $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldstr, $newVer)
        $il.Emit([Mono.Cecil.Cil.OpCodes]::Callvirt, $stringReplace)
        $il.Emit([Mono.Cecil.Cil.OpCodes]::Callvirt, $setUrl)
        $il.Append($Lskip)
        # LocalPath
        $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldloc, $vE)
        $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldloc, $vE)
        $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldfld, $fldLocalPath)
        $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldstr, $oldVer)
        $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldstr, $newVer)
        $il.Emit([Mono.Cecil.Cil.OpCodes]::Callvirt, $stringReplace)
        $il.Emit([Mono.Cecil.Cil.OpCodes]::Stfld, $fldLocalPath)
        # SHA1
        $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldloc, $vE)
        $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldstr, $sha1)
        $il.Emit([Mono.Cecil.Cil.OpCodes]::Stfld, $fldSHA1)
        # Size
        $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldloc, $vE)
        $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldc_I8, $size)
        $il.Emit([Mono.Cecil.Cil.OpCodes]::Stfld, $fldSize)
        $il.Emit([Mono.Cecil.Cil.OpCodes]::Br, $Linc)
    }

    $Lcheck = New-Label
    $Lbody = New-Label
    $Linc = New-Label
    $Lend = New-Label
    $Lc1 = New-Label
    $Lc2 = New-Label
    $Lc3 = New-Label
    $Lc4 = New-Label
    $Lc5 = New-Label
    $Lc6 = New-Label
    $Lc7 = New-Label
    $Ljar1 = New-Label
    $Ljar3 = New-Label

    # i = 0
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldc_I4_0)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Stloc, $vI)
    # while (i < Libs.Count)
    $il.Append($Lcheck)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldloc, $vI)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldarg_0)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Callvirt, $listCount)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Bge, $Lend)
    # e = Libs(i); n = e.OriginalName
    $il.Append($Lbody)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldarg_0)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldloc, $vI)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Callvirt, $listItem)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Stloc, $vE)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldloc, $vE)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldfld, $fldOriginalName)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Stloc, $vN)

    # 3.4.1 普通条目（新格式为 classpath jar；老格式可能还有 IsNatives=True 的 natives 条目）
    $il.Append($Lc1)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldloc, $vN)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldstr, 'org.lwjgl:lwjgl-freetype:3.4.1')
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Call, $stringEquals)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Brfalse, $Lc2)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldloc, $vE)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldfld, $fldIsNatives)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Brfalse, $Ljar1)
    Add-PatchBlock '3.4.1' '3.4.1-mojang-2.15.0.3' 'c9d78fd1df6e7ff7eff4db0126786755a6a19cd9' 1190827
    $il.Append($Ljar1)
    Add-PatchBlock '3.4.1' '3.4.1-mojang-2.15.0.3' 'adc701da456af7e4efd08385e55428ce986739e8' 465189

    # 3.4.1:natives-windows
    $il.Append($Lc2)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldloc, $vN)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldstr, 'org.lwjgl:lwjgl-freetype:3.4.1:natives-windows')
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Call, $stringEquals)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Brfalse, $Lc5)
    Add-PatchBlock '3.4.1' '3.4.1-mojang-2.15.0.3' 'c9d78fd1df6e7ff7eff4db0126786755a6a19cd9' 1190827

    # 3.4.1:natives-windows-x86（PCL 在 Windows 上不会按 arch 过滤规则，32 位条目也会进入 classpath）
    $il.Append($Lc5)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldloc, $vN)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldstr, 'org.lwjgl:lwjgl-freetype:3.4.1:natives-windows-x86')
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Call, $stringEquals)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Brfalse, $Lc6)
    Add-PatchBlock '3.4.1' '3.4.1-mojang-2.15.0.3' 'cae34fec6b4622218af1e3b14af90fef58df3013' 1000778

    # 3.4.1:natives-windows-arm64
    $il.Append($Lc6)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldloc, $vN)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldstr, 'org.lwjgl:lwjgl-freetype:3.4.1:natives-windows-arm64')
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Call, $stringEquals)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Brfalse, $Lc3)
    Add-PatchBlock '3.4.1' '3.4.1-mojang-2.15.0.3' 'c97ff519f79011208e5fb8be9bed7743d3b6da51' 1043882

    # 3.4.3 普通条目
    $il.Append($Lc3)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldloc, $vN)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldstr, 'org.lwjgl:lwjgl-freetype:3.4.3')
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Call, $stringEquals)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Brfalse, $Lc4)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldloc, $vE)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldfld, $fldIsNatives)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Brfalse, $Ljar3)
    Add-PatchBlock '3.4.3' '3.4.3-mojang-2.15.0' 'f85d0f5acaa594f9e93d657f8feff85d6a427b6a' 1190826
    $il.Append($Ljar3)
    Add-PatchBlock '3.4.3' '3.4.3-mojang-2.15.0' '134bc57b83e78a7f954a0f078093e319739d42ea' 469281

    # 3.4.3:natives-windows
    $il.Append($Lc4)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldloc, $vN)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldstr, 'org.lwjgl:lwjgl-freetype:3.4.3:natives-windows')
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Call, $stringEquals)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Brfalse, $Lc7)
    Add-PatchBlock '3.4.3' '3.4.3-mojang-2.15.0' 'f85d0f5acaa594f9e93d657f8feff85d6a427b6a' 1190826

    # 3.4.3:natives-windows-arm64（官方未发布 3.4.3 的 x86 修补版，故 x86 不处理）
    $il.Append($Lc7)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldloc, $vN)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldstr, 'org.lwjgl:lwjgl-freetype:3.4.3:natives-windows-arm64')
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Call, $stringEquals)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Brfalse, $Linc)
    Add-PatchBlock '3.4.3' '3.4.3-mojang-2.15.0' '5f475c76490bb368f235017985d8d9dc6b5b5121' 1043884

    # i += 1; 循环
    $il.Append($Linc)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldloc, $vI)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Ldc_I4_1)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Add)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Stloc, $vI)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Br, $Lcheck)
    # return
    $il.Append($Lend)
    $il.Emit([Mono.Cecil.Cil.OpCodes]::Ret)

    # ---------- 在 McLibListGetWithJson 返回前调用 Helper ----------
    $tBody = $target.Body
    $tIl = $tBody.GetILProcessor()
    $retIns = $tBody.Instructions[$tBody.Instructions.Count - 1]
    if ($retIns.OpCode.Code -ne [Mono.Cecil.Cil.Code]::Ret) { throw 'Patch I: 目标方法末尾不是 ret' }
    foreach ($ins in $tBody.Instructions) {
        if ($ins.Operand -is [Mono.Cecil.Cil.Instruction] -and [object]::ReferenceEquals($ins.Operand, $retIns)) {
            throw 'Patch I: 存在跳转到 ret 的分支，注入点不安全'
        }
    }
    foreach ($eh in $tBody.ExceptionHandlers) {
        if ($null -eq $eh.TryStart -or $null -eq $eh.TryEnd -or $null -eq $eh.HandlerStart) { throw 'Patch I: 异常处理结构与预期不符' }
        if ($null -eq $eh.HandlerEnd) { throw 'Patch I: finally 处理块延伸到方法末尾，注入点不安全' }
        if ([object]::ReferenceEquals($eh.TryStart, $retIns) -or [object]::ReferenceEquals($eh.TryEnd, $retIns) -or
            [object]::ReferenceEquals($eh.HandlerStart, $retIns) -or [object]::ReferenceEquals($eh.HandlerEnd, $retIns)) {
            throw 'Patch I: ret 位于异常处理边界，注入点不安全'
        }
    }

    $vResult = New-Object Mono.Cecil.Cil.VariableDefinition -ArgumentList (, $listType)
    [void]$tBody.Variables.Add($vResult)
    $i1 = [Mono.Cecil.Cil.Instruction]::Create([Mono.Cecil.Cil.OpCodes]::Stloc, $vResult)
    $i2 = [Mono.Cecil.Cil.Instruction]::Create([Mono.Cecil.Cil.OpCodes]::Ldloc, $vResult)
    $i3 = [Mono.Cecil.Cil.Instruction]::Create([Mono.Cecil.Cil.OpCodes]::Call, $helper)
    $i4 = [Mono.Cecil.Cil.Instruction]::Create([Mono.Cecil.Cil.OpCodes]::Ldloc, $vResult)
    $tIl.InsertBefore($retIns, $i1)
    $tIl.InsertBefore($retIns, $i2)
    $tIl.InsertBefore($retIns, $i3)
    $tIl.InsertBefore($retIns, $i4)

    Write-Output 'Patch I done (lwjgl-freetype 3.4.1/3.4.3 -> Mojang 2.15.0 build)'
}