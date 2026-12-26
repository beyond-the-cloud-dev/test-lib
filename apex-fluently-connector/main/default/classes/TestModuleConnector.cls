/**
 * Copyright (c) 2027 Beyond The Cloud Sp. z o.o. (BeyondTheCloud.Dev)
 * Licensed under the MIT License (https://github.com/beyond-the-cloud-dev/test-lib/blob/main/LICENSE)
 *
 * v1.1.0
 *
 * PMD False Positives:
 * - AvoidGlobalModifier: Callers in another namespace reach only global classes
 * - ApexDoc: Variable names are self-documented.
 **/
@SuppressWarnings('PMD.AvoidGlobalModifier,PMD.ApexDoc')
global inherited sharing class TestModuleConnector implements Callable, TestModule.Connector {
    private static final Map<String, Action> ACTIONS = new Map<String, Action>{ 'describe' => new Describe(), 'describeModules' => new DescribeModules() };
    private static final String NAMESPACE = TestModule.class.getName().removeEnd('TestModule').removeEnd('.');
    private static final Map<String, ModuleRole> INTERFACE_NAME_TO_ROLE = new Map<String, ModuleRole>{
        'TestModule.BuilderProvider' => ModuleRole.BUILDER,
        'TestModule.MockerProvider' => ModuleRole.MOCKER
    };

    @TestVisible
    private static List<ApexTypeImplementor> mockedImplementors;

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
                String moduleName = nameOf(provider);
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

    private static List<ApexTypeImplementor> implementorsOf(Set<String> interfaceNames) {
        return mockedImplementors ??
            [
                SELECT ClassName, ClassNamespacePrefix, InterfaceName
                FROM ApexTypeImplementor
                WHERE InterfaceName IN :interfaceNames AND InterfaceNamespacePrefix = :NAMESPACE AND IsConcrete = TRUE
                WITH SYSTEM_MODE
            ];
    }

    private static String nameOf(ApexTypeImplementor implementor) {
        return String.isBlank(implementor.ClassNamespacePrefix) ? implementor.ClassName : implementor.ClassNamespacePrefix + '.' + implementor.ClassName;
    }
}
