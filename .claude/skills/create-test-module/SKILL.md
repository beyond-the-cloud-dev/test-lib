---
name: create-test-module
description: Use when creating or changing a Test Lib module in Apex, a class such as AccountTestModule or InvoiceTestModule with a Builder and/or a Mocker, or when an Apex test needs test data for an object that has no TestModule class yet.
---

# Create a Test Module

A test module is one class per object that creates its test records. Tests get them through two static methods: `AccountTestModule.Builder()` for records that can be saved, and `AccountTestModule.Mocker()` for records that only exist in memory.

- If the object already has a module, add to that class. Never write a second one.
- If the project has no `TestModule.cls`, Test Lib is installed as a package with the namespace `btcdev`, or not at all. With the package, put the namespace in front of every `TestModule.`, as in `implements btcdev.TestModule.BuilderProvider` and `extends btcdev.TestModule.RecordBuilder`.

## Builder or Mocker

| | Builder | Mocker |
|---|---|---|
| Use it when | the tested code queries or saves records | the tested code works only with the records you pass in |
| Saves records | `buildAndInsert()` does, `build()` leaves it to the tested code | never |
| Id | real, after the insert | fake, with `setFakeId()` |
| Parent fields, child records, read-only fields | not possible | `set('Parent.Name', ...)`, `setChildren('Contacts', ...)`, `set(Account.CreatedDate, ...)` |
| Named templates | `useTemplate('enterprise')` | not available, write a method with `set` calls |

Add only the ones the tests need, each with its interface: `TestModule.BuilderProvider` or `TestModule.MockerProvider`. Since v1.0.0 the interfaces have no methods. They only mark what a module offers, so all modules can be found and listed.

## Parts of a module

1. `@IsTest public class <Object>TestModule` in its own file, next to the other modules. `Invoice__c` becomes `InvoiceTestModule`.
2. `public static Builder Builder()` and `public static Mocker Mocker()`. Tests call these, never `new`.
3. Inner classes named `Builder` and `Mocker` that extend `TestModule.RecordBuilder` and `TestModule.RecordMocker`. Their constructors are `private`, so `new AccountTestModule.Builder()` doesn't compile in a test.
4. A `with...` method for each field that tests often change. It calls `super` and returns `this`. Tests set all other fields with `set(Account.Phone, ...)`.
5. A named template for each combination of fields that tests often need, such as `enterprise`, with a method of the same name.
6. `private` inner classes for the templates and randomizers.

```apex
@IsTest
public class AccountTestModule implements TestModule.BuilderProvider, TestModule.MockerProvider {
    public static Builder Builder() {
        return new Builder();
    }

    public static Mocker Mocker() {
        return new Mocker();
    }

    public class Builder extends TestModule.RecordBuilder {
        private Builder() {
            super(new Templates());
        }

        public Builder withName(String name) {
            super.set(Account.Name, name);
            return this;
        }

        public Builder enterprise() {
            super.useTemplate('enterprise');
            return this;
        }

        public Builder withAccountRandomizer() {
            super.withRandomizer(new AccountRandomizer());
            return this;
        }
    }

    public class Mocker extends TestModule.RecordMocker {
        private Mocker() {
            super(new Account(Name = 'Test Account', Industry = 'Technology'));
        }

        public Mocker withParentName(String parentName) {
            super.set('Parent.Name', parentName);
            return this;
        }

        public Mocker withContacts(List<Contact> contacts) {
            super.setChildren('Contacts', contacts);
            return this;
        }
    }

    private class Templates implements TestModule.Template {
        public SObject defaultTemplate() {
            return new Account(Name = 'Test Account', Industry = 'Technology');
        }

        public Map<String, SObject> templates() {
            return new Map<String, SObject>{ 'enterprise' => new Account(Name = 'Enterprise Account', Industry = 'Technology', AnnualRevenue = 1000000) };
        }
    }

    private class AccountRandomizer implements TestModule.RecordRandomizer {
        public Map<SObjectField, TestModule.FieldRandomizer> randomizers() {
            return new Map<SObjectField, TestModule.FieldRandomizer>{
                Account.Name => new CompanyNameRandomizer(),
                Account.Industry => TestModule.ListRandomizer(new List<Object>{ 'Technology', 'Finance', 'Healthcare' })
            };
        }
    }

    private class CompanyNameRandomizer implements TestModule.FieldRandomizer {
        public Object generate(Integer index) {
            return 'Company ' + (index + 1);
        }
    }
}
```

- The Builder's default record must be complete enough to insert: all required fields, and whatever the validation rules ask for. The Mocker's default record only needs the fields the tested code reads.
- Set read-only fields with `super.set(...)` in the Mocker's constructor, because `new Opportunity(IsClosed = true)` doesn't compile.
- Without named templates, skip the `Templates` class and pass the record: `super(new Account(Name = 'Test Account'))`.
- A single field can have its own randomizer: `super.withRandomizer(Account.Name, new CompanyNameRandomizer())`.
- Use field tokens such as `Account.Name`, and strings only for paths such as `'Parent.Name'`. The Mocker doesn't check strings, so a typo can give you a wrong record instead of an error.

## Required parents

A module can't invent the parent record. If the object can't be saved without one, make it an argument and offer no version without it. A test that forgets it then doesn't compile.

```apex
public static Builder Builder(Id accountId, Id contactId) {
    return new Builder(accountId, contactId);
}

public class Builder extends TestModule.RecordBuilder {
    private Builder(Id accountId, Id contactId) {
        super(new AccountContactRelation(AccountId = accountId, ContactId = contactId));
    }
}
```

Optional fields stay `with...` methods. Tests create the parents with their own modules, as in the next example, or insert them directly if there is no module yet.

A Mocker saves nothing, so it needs no parents. A test that wants a parent Id in memory sets a fake one: `set(Contact.AccountId, TestModule.fakeId(Account.SObjectType))`.

## In a test

Cast single records. Lists need no cast.

```apex
Account acme = (Account) AccountTestModule.Builder().enterprise().withName('Acme').buildAndInsert();
List<Account> accounts = AccountTestModule.Builder().withAccountRandomizer().buildAndInsert(200);

Contact consultant = (Contact) ContactTestModule.Builder().set(Contact.AccountId, accounts[0].Id).buildAndInsert();
AccountContactRelation relation = (AccountContactRelation) AccountContactRelationTestModule.Builder(acme.Id, consultant.Id).buildAndInsert();

List<Contact> contacts = ContactTestModule.Mocker().build(3);
Account mockedAccount = (Account) AccountTestModule.Mocker().withContacts(contacts).setFakeId().build();
```

Don't name a variable like its type. After `Account account = new Account(Name = 'Acme')`, `Account.Name` means the text `Acme` and not the field. `set(Account.Name, ...)` then fails with `Invalid field Acme for Account`, or does nothing on a Mocker.

## Common mistakes

| What happens | Why, and what to do |
|---|---|
| Tests call `new AccountTestModule().Builder()` | The methods aren't static. `TestModule_Test.cls` does this because its modules are inner classes, which can't have static methods. Don't copy that shape. |
| `Method does not exist ... from the type TestModule.RecordBuilder` or `RecordMocker` | Inherited methods such as `set`, `setFakeId`, `withRecordType` and `withRandomizer` return the base type. Call the module's own methods first, or wrap the call in a `with...` method. |
| A value set earlier is gone | A template overwrites the fields it contains, so call its method first. A randomizer runs last and wins over `set`, so add it in a `with...` method, not in the constructor. |
| Saving fails with a duplicate error | Give the fields that must differ a randomizer. Its index starts at 0 on every call, so if a test calls the Builder twice, add `UUID.randomUUID()` to the text. |
| `Invalid field Account.Name for Contact` or `Field CreatedDate is not editable` | A Builder can't set parent or read-only fields. Use the Mocker. If the tested code queries the record, save the parent first and set its Id. For `CreatedDate`, call `Test.setCreatedDate` after the insert. |
| `Cannot deserialize instance of <unknown>` for a mocked parent field | The field name is misspelled, or the parent can be more than one object, such as `Owner` of a Case. For such a parent, set the type too: `super.set('Owner.attributes.type', 'User')`. |

Before you finish, compile the module and run tests that use everything you added. If a part has no test yet, write a temporary one and delete it afterwards.
