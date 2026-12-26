/**
 * Copyright (c) 2027 Beyond The Cloud Sp. z o.o. (BeyondTheCloud.Dev)
 * Licensed under the MIT License (https://github.com/beyond-the-cloud-dev/test-lib/blob/main/LICENSE)
 *
 * v1.1.0
 *
 * PMD False Positives:
 * - AvoidGlobalModifier: Callers in another namespace reach only global classes
 * - ApexDoc: Variable names are self-documented.
 * - AvoidNonRestrictiveQueries: describeSuites lists every test suite of the org
 **/
@SuppressWarnings('PMD.AvoidGlobalModifier,PMD.ApexDoc,PMD.AvoidNonRestrictiveQueries')
global inherited sharing class TestModuleConnector implements Callable, TestModule.Connector {
    private static final Map<String, Action> ACTIONS = new Map<String, Action>{
        'describe' => new Describe(),
        'describeModules' => new DescribeModules(),
        'describeSuites' => new DescribeSuites()
    };
    private static final String NAMESPACE = TestModule.class.getName().removeEnd('TestModule').removeEnd('.');
    private static final Map<String, ModuleRole> INTERFACE_NAME_TO_ROLE = new Map<String, ModuleRole>{
        'TestModule.BuilderProvider' => ModuleRole.BUILDER,
        'TestModule.MockerProvider' => ModuleRole.MOCKER
    };

    @TestVisible
    private static List<ApexTypeImplementor> mockedImplementors;
    @TestVisible
    private static List<ApexTestSuite> mockedSuites;

    private interface Action {
        Object run();
    }

    global Object call(String action, Map<String, Object> args) {
        Action handler = ACTIONS.get(action);

        if (handler == null) {
            throw new IllegalArgumentException('TestModuleConnector does not know action "' + action + '". Known actions: ' + String.join(ACTIONS.keySet(), ', '));
        }

        return JSON.serialize(handler.run());
    }

    private class Describe implements Action {
        public Object run() {
            return new Map<String, Object>{ 'version' => '1.1.0', 'namespace' => NAMESPACE, 'actions' => ACTIONS.keySet() };
        }
    }

    private class DescribeModules implements Action {
        public Object run() {
            Map<String, ModuleInfo> moduleNameToInfo = new Map<String, ModuleInfo>();

            // Apex runs the methods of a test class only in a test, so a module is described by the interfaces it implements, without calling it.
            for (ApexTypeImplementor provider : implementorsOf(INTERFACE_NAME_TO_ROLE.keySet())) {
                String moduleName = nameOf(provider.ClassNamespacePrefix, provider.ClassName);
                ModuleInfo info = moduleNameToInfo.get(moduleName) ?? new ModuleInfo();

                info.roles.add(INTERFACE_NAME_TO_ROLE.get(provider.InterfaceName));

                moduleNameToInfo.put(moduleName, info);
            }

            return new Map<String, Object>{ 'moduleNameToInfo' => moduleNameToInfo };
        }
    }

    private class ModuleInfo {
        // ApexTypeImplementor returns an interface twice for a class that declares it and also inherits it, so a set keeps each role once.
        public Set<ModuleRole> roles = new Set<ModuleRole>();
    }

    private enum ModuleRole {
        BUILDER,
        MOCKER
    }

    private class DescribeSuites implements Action {
        public Object run() {
            Map<String, SuiteInfo> suiteNameToInfo = new Map<String, SuiteInfo>();

            for (ApexTestSuite suite : suites()) {
                SuiteInfo info = new SuiteInfo();

                for (TestSuiteMembership membership : suite.ApexClassJunctions) {
                    info.classNames.add(nameOf(membership.ApexClass.NamespacePrefix, membership.ApexClass.Name));
                }

                suiteNameToInfo.put(suite.TestSuiteName, info);
            }

            return new Map<String, Object>{ 'suiteNameToInfo' => suiteNameToInfo };
        }
    }

    private class SuiteInfo {
        public List<String> classNames = new List<String>();
    }

    private static List<ApexTypeImplementor> implementorsOf(Set<String> interfaceNames) {
        return mockedImplementors ??
            [
                SELECT ClassName, ClassNamespacePrefix, InterfaceName
                FROM ApexTypeImplementor
                WHERE InterfaceName IN :interfaceNames AND InterfaceNamespacePrefix = :NAMESPACE AND IsConcrete = TRUE
                WITH SYSTEM_MODE
            ];
    }

    private static List<ApexTestSuite> suites() {
        // ApexClassJunctions is the platform's name for the classes of a suite.
        // Without SYSTEM_MODE, a user who lacks View Setup and Configuration gets "Access to entity 'ApexTestSuite' denied".
        return mockedSuites ??
            [
                SELECT TestSuiteName, (SELECT ApexClass.Name, ApexClass.NamespacePrefix FROM ApexClassJunctions)
                FROM ApexTestSuite
                WITH SYSTEM_MODE
            ];
    }

    private static String nameOf(String namespacePrefix, String className) {
        return String.isBlank(namespacePrefix) ? className : namespacePrefix + '.' + className;
    }
}
