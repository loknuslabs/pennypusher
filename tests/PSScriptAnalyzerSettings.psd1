@{
    Severity = 'Error', 'Warning'
    ExcludeRules = @(
        # These scripts talk to a person at a terminal.
        'PSAvoidUsingWriteHost'
        # Functions here are named for reading, not as commands for others.
        'PSUseApprovedVerbs', 'PSUseSingularNouns', 'PSUseShouldProcessForStateChangingFunctions'
        # The log must never stop an installation.
        'PSAvoidUsingEmptyCatchBlock'
        # Every script shares common.ps1 and reads settings by name, which the analyzer can't follow.
        'PSUseDeclaredVarsMoreThanAssignments', 'PSReviewUnusedParameter'
        # Docker needs passwords as text. They are kept out of the log and never are an option.
        'PSAvoidUsingPlainTextForPassword', 'PSAvoidUsingUsernameAndPasswordParams'
    )
}
