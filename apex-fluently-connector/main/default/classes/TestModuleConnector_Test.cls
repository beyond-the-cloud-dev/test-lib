/**
 * @description Tests for the TestModuleConnector class.
 * Copyright (c) 2027 Beyond The Cloud Sp. z o.o. (BeyondTheCloud.Dev)
 * Licensed under the MIT License (https://github.com/beyond-the-cloud-dev/test-lib/blob/main/LICENSE)
 *
 * v1.1.0
 *
 * PMD False Positives:
 * - ApexUnitTestClassShouldHaveRunAs: The connector does not branch on the running user, so running as one proves nothing
 **/
@SuppressWarnings('PMD.ApexUnitTestClassShouldHaveRunAs')
@IsTest(IsParallel=true)
private class TestModuleConnector_Test {
    @IsTest
    static void markedAsConnector() {
        // Test
        Callable connector = callable();

        // Verify
        Assert.isInstanceOfType(connector, TestModule.Connector.class, 'TestModuleConnector should be marked with the TestModule.Connector interface.');
    }

    @IsTest
    static void describe() {
        // Test
        Map<String, Object> result = call('describe', null);

        // Verify
        Assert.isTrue(Pattern.matches('\\d+\\.\\d+\\.\\d+', (String) result.get('version')), 'The version should be MAJOR.MINOR.PATCH.');
        Assert.areEqual(new List<Object>{ 'describe', 'describeModules' }, result.get('actions'), 'The actions should match the expected ones.');
        Assert.areEqual(TestModule.class.getName().removeEnd('TestModule').removeEnd('.'), result.get('namespace'), 'The namespace should be the one Test Lib runs in.');
    }

    @IsTest
    static void describeWithUnknownArguments() {
        // Test
        Map<String, Object> result = call('describe', new Map<String, Object>{ 'addedInALaterVersion' => true });

        // Verify
        Assert.areEqual(call('describe', null), result, 'Unknown arguments should be ignored.');
    }

    @IsTest
    static void unknownActionException() {
        // Setup
        Exception callableException = null;

        // Test
        try {
            callable().call('deleteEverything', null);
        } catch (Exception e) {
            callableException = e;
        }

        // Verify
        Assert.isInstanceOfType(callableException, IllegalArgumentException.class, 'An unknown action should be rejected with an IllegalArgumentException.');
        Assert.areEqual(
            'TestModuleConnector does not know action "deleteEverything". Known actions: describe, describeModules',
            callableException.getMessage(),
            'The exception message should match the expected one.'
        );
    }

    @IsTest
    static void describeModules() {
        // Setup
        TestModuleConnector.mockedImplementors = new List<ApexTypeImplementor>{
            implementor(null, 'AccountTestModule', 'TestModule.BuilderProvider'),
            implementor(null, 'AccountTestModule', 'TestModule.MockerProvider'),
            implementor(null, 'OrderTestModule', 'TestModule.BuilderProvider'),
            implementor('acme', 'InvoiceTestModule', 'TestModule.MockerProvider')
        };

        // Test
        Map<String, Object> result = call('describeModules', null);

        // Verify
        Assert.areEqual(
            new Map<String, Object>{
                'AccountTestModule' => new Map<String, Object>{ 'roles' => new List<Object>{ 'BUILDER', 'MOCKER' } },
                'OrderTestModule' => new Map<String, Object>{ 'roles' => new List<Object>{ 'BUILDER' } },
                'acme.InvoiceTestModule' => new Map<String, Object>{ 'roles' => new List<Object>{ 'MOCKER' } }
            },
            result.get('moduleNameToInfo'),
            'Each module should be listed once, with the roles its provider interfaces give it.'
        );
    }

    @IsTest
    static void describeModulesWithInterfaceListedTwice() {
        // Setup
        TestModuleConnector.mockedImplementors = new List<ApexTypeImplementor>{
            implementor(null, 'AccountTestModule', 'TestModule.BuilderProvider'),
            implementor(null, 'AccountTestModule', 'TestModule.BuilderProvider')
        };

        // Test
        Map<String, Object> result = call('describeModules', null);

        // Verify
        Assert.areEqual(
            new Map<String, Object>{ 'AccountTestModule' => new Map<String, Object>{ 'roles' => new List<Object>{ 'BUILDER' } } },
            result.get('moduleNameToInfo'),
            'A role should be listed once when a module declares an interface and also inherits it, because ApexTypeImplementor then returns the interface twice.'
        );
    }

    @IsTest
    static void describeModulesWithoutModules() {
        // Setup
        TestModuleConnector.mockedImplementors = new List<ApexTypeImplementor>();

        // Test
        Map<String, Object> result = call('describeModules', null);

        // Verify
        Assert.areEqual(
            new Map<String, Object>{ 'moduleNameToInfo' => new Map<String, Object>() },
            result,
            'The modules should be empty when no class implements a provider interface.'
        );
    }

    @IsTest
    static void describeModulesNotMocked() {
        // Test
        Map<String, Object> result = call('describeModules', null);

        // Verify
        Assert.areEqual(new Set<String>{ 'moduleNameToInfo' }, result.keySet(), 'The ApexTypeImplementor query should run.');
    }

    private static ApexTypeImplementor implementor(String classNamespacePrefix, String className, String interfaceName) {
        // JSON sets the fields, which are not writable.
        return (ApexTypeImplementor) JSON.deserialize(
            JSON.serialize(new Map<String, Object>{ 'ClassNamespacePrefix' => classNamespacePrefix, 'ClassName' => className, 'InterfaceName' => interfaceName }),
            ApexTypeImplementor.class
        );
    }

    private static Map<String, Object> call(String action, Map<String, Object> args) {
        return (Map<String, Object>) JSON.deserializeUntyped((String) callable().call(action, args));
    }

    private static Callable callable() {
        return (Callable) Type.forName('TestModuleConnector').newInstance();
    }
}
