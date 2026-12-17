# ============================================================================
# PSScriptAnalyzer - reglas del proyecto (spec-calidad.md RC-02)
# ============================================================================
@{
    Severity = @('Error', 'Warning')

    IncludeRules = @(
        'PSAvoidUsingInvokeExpression'
        'PSAvoidUsingPlainTextForPassword'
        'PSAvoidUsingConvertToSecureStringWithPlainText'
        'PSUseApprovedVerbs'
        'PSUseCompatibleSyntax'
        'PSUseCompatibleCommands'
        'PSPossibleIncorrectComparisonWithNull'
        'PSAvoidGlobalVars'
        'PSAvoidUsingWriteHost'
    )

    ExcludeRules = @(
        # La app escribe en consola a proposito cuando no se ejecuta como .exe.
        'PSAvoidUsingWriteHost'
        # Los textos visibles estan en espanol y usan acentos; no es un error.
        'PSUseSingularNouns'
    )

    Rules = @{
        PSUseCompatibleSyntax = @{
            # Windows PowerShell 5.1 es el objetivo principal.
            Enable = $true
            TargetVersions = @('5.1', '7.0')
        }
        PSAvoidUsingWriteHost = @{
            Enable = $false
        }
    }
}