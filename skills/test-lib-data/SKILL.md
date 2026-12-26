---
name: test-lib-data
description: Use when an Apex test needs test data in a project with Test Lib (a TestModule.cls class or the btcdev package), such as records to insert, @TestSetup data, a test data factory, fake Ids, or formula, system, parent or child fields without DML. Also use when creating or changing a module class such as AccountTestModule or InvoiceTestModule with a Builder and/or a Mocker.
---

# Test Lib: Test Data

Each object has one test module, a class such as `AccountTestModule` that creates its test records. Tests get them through two static methods: `AccountTestModule.Builder()` for records that can be saved, and `AccountTestModule.Mocker()` for records that only exist in memory.

- Look for the object's module first and add to it. Never write a second one or another `TestDataFactory`.
- If the project has no `TestModule.cls`, Test Lib is installed as a package with the namespace `btcdev`, or not at all. With the package, put the namespace in front of every `TestModule.`, as in `implements btcdev.TestModule.BuilderProvider` and `extends btcdev.TestModule.RecordBuilder`.

## Builder or Mocker

| | Builder | Mocker |
|---|---|---|
| Use it when | triggers, queries, sharing or saving are part of the test | the tested code works only with the records you pass in |
| Saves records | `buildAndInsert()` does, `build()` leaves it to the tested code | never |
| Id | real, after the insert | fake, with `setFakeId()` |
| Parent fields, child records, formulas, system fields | not possible | `set('Parent.Name', ...)`, `setChildren('Contacts', ...)`, `set(Account.CreatedDate, ...)` |
| Named templates | `useTemplate('enterprise')` | not available, write a method with `set` calls |

If both would work, take the Mocker. It is faster, and the test doesn't break when someone adds a validation rule.

## Parts of a module

A module has a Builder, a Mocker or both. Add only what the tests need, each with its interface: `TestModule.BuilderProvider` or `TestModule.MockerProvider`. Since v1.0.0 the interfaces have no methods. They only mark what a module offers, so all modules can be found and listed.

1. `@IsTest public class <Object>TestModule` in its own file, next to the other modules. `Invoice__c` becomes `InvoiceTestModule`.
2. `public static Builder Builder()` and `public static Mocker Mocker()`. Tests call these, never `new`.
3. Inner classes named `Builder` and `Mocker` that extend `TestModule.RecordBuilder` and `TestModule.RecordMocker`. Their constructors are `private`, so `new AccountTestModule.Builder()` doesn't compile in a test.
4. A `with...` method for each field that tests often change. It calls `super` and returns `this`. Tests set all other fields with `set(Account.Phone, ...)` at the end of the chain.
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

- The Builder's default record must be complete enough to insert: all required fields, and whatever the validation rules ask for. The Mocker's default record only needs the fields the tested code reads. If both are the same, the Mocker can share it with `super(new Templates())`.
- Set read-only fields with `super.set(...)` in the Mocker's constructor, because `new Opportunity(IsClosed = true)` doesn't compile.
- Without named templates, skip the `Templates` class and pass the record: `super(new Account(Name = 'Test Account'))`.
- Use field tokens such as `Account.Name`, and strings only for parent fields such as `'Parent.Name'` or `'Account.Parent.Name'`. The Mocker doesn't check strings, so a typo can give you a wrong record instead of an error.

## Required parents

A module can't invent the parent record. If the object can't be saved without one, make it an argument and offer no version without it. A test that forgets it then doesn't compile.

```apex
public static Builder Builder(Id opportunityId, Id contactId) {
    return new Builder(opportunityId, contactId);
}

public class Builder extends TestModule.RecordBuilder {
    private Builder(Id opportunityId, Id contactId) {
        super(new OpportunityContactRole(OpportunityId = opportunityId, ContactId = contactId));
    }
}
```

Optional fields stay `with...` methods. Tests create the parents with their own modules, as in the next example, or insert them directly if there is no module yet. A Mocker saves nothing, so it needs no parents.

## In a test

Cast single records. Lists need no cast.

```apex
Account acme = (Account) AccountTestModule.Builder().enterprise().withName('Acme').buildAndInsert();
List<Account> accounts = AccountTestModule.Builder().withAccountRandomizer().buildAndInsert(200);

Contact buyer = (Contact) ContactTestModule.Builder().set(Contact.AccountId, acme.Id).buildAndInsert();
Opportunity renewal = (Opportunity) OpportunityTestModule.Builder().set(Opportunity.AccountId, acme.Id).buildAndInsert();
OpportunityContactRole role = (OpportunityContactRole) OpportunityContactRoleTestModule.Builder(renewal.Id, buyer.Id).buildAndInsert();

List<Contact> contacts = ContactTestModule.Mocker().build(3);
Account mockedAccount = (Account) AccountTestModule.Mocker().withContacts(contacts).setFakeId().build();
```

- Set only the fields the test is about. The rest comes from the default record.
- For many records, call `buildAndInsert(200)` once and not `buildAndInsert()` in a loop.
- `TestModule.fakeId(Account.SObjectType)` returns a new valid Id each time. Use it for lookups in memory, as in `set(Contact.AccountId, TestModule.fakeId(Account.SObjectType))`, for records you create with `new`, and for Ids you pass to the tested code. Never write Ids by hand.
- `withRecordType('Partner')` takes the developer name of the record type. A wrong name gives no error and leaves `RecordTypeId` empty. If the object has no record types, a Builder fails with `Invalid field RecordTypeId`.
- `buildAndInsert` saves in system mode. Use it for the data, and test permissions on your own code.
- Don't name a variable like its type. After `Account account = new Account(Name = 'Acme')`, `Account.Name` means the text `Acme` and not the field. `set(Account.Name, ...)` then fails with `Invalid field Acme for Account`, or does nothing on a Mocker.

## Different values per record

`build(5)` gives you five records with the same values. A randomizer changes fields from record to record. Despite the name, the values aren't random: they follow the index of the record, so a test gives the same result every time.

- `TestModule.ListRandomizer(...)` goes through a list of values and starts again at the end.
- A class that implements `TestModule.FieldRandomizer` makes the value for one field from the index. Use it for values that must differ, such as the email `'contact' + index + '@example.com'`.
- A class that implements `TestModule.RecordRandomizer` sets several fields, like `AccountRandomizer` in the module above.

For one field in one test, call `withRandomizer(Account.Industry, TestModule.ListRandomizer(new List<Object>{ 'Technology', 'Finance' }))`.

## Common mistakes

| What happens | Why, and what to do |
|---|---|
| Tests call `new AccountTestModule().Builder()` | The methods aren't static. `TestModule_Test.cls` does this because its modules are inner classes, which can't have static methods. Don't copy that shape. |
| `Method does not exist ... from the type TestModule.RecordBuilder` or `RecordMocker` | Inherited methods such as `set`, `setFakeId`, `withRecordType` and `withRandomizer` return the base type. Call the module's own methods first, or wrap the call in a `with...` method. |
| A value set earlier is gone | A template overwrites the fields it contains, so call its method first. A randomizer runs last and wins over `set`, so add it in a `with...` method, not in the constructor. |
| Saving fails with a duplicate error | Give the fields that must differ a randomizer. Its index starts at 0 on every call, so if a test calls the Builder twice, add `UUID.randomUUID()` to the text. Do the same for a `Username`, which must be unique across all Salesforce orgs. |
| `Invalid field Account.Name for Contact` or `Field CreatedDate is not editable` | A Builder can't set parent or read-only fields. Use the Mocker. If the tested code queries the record, save the parent first and set its Id. For `CreatedDate`, call `Test.setCreatedDate` after the insert. |
| `Cannot deserialize instance of <unknown>` for a mocked parent field | The field name is misspelled, or the parent can be more than one object, such as `Owner` of a Case. For such a parent, set the type too: `super.set('Owner.attributes.type', 'User')`. |

Before you finish, compile the module and run tests that use everything you added. If a part has no test yet, write a temporary one and delete it afterwards.
