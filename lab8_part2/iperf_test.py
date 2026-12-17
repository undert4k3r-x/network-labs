# Імпортуємо модуль, у якому написаний парсер
import parser

MIN_TRANSFER = 2    # МБайт
MIN_BITRATE = 20    # Мбіт/с


class TestSuite():
    def test_iperf3_client_connection(self, client):
        """Перевіряємо пропускну здатність: за виводом iperf-клієнта переконуємося, що Transfer та
        Bitrate у межах норми й не менші заданих значень. Перед цим перевіряємо, що клієнт
        не повертає помилку (stderr порожній).

        :param client: фікстура клієнта -> (stdout, stderr)
        """
        result, error = client
        assert not error, f'Помилка iperf-клієнта: {error}'

        intervals = parser.parser(result)
        assert intervals, 'Вивід iperf не містить жодного інтервалу'
        for value in intervals:
            assert value['Transfer'] > MIN_TRANSFER, f'Transfer {value["Transfer"]} МБайт <= {MIN_TRANSFER}: {value}'
            assert value['Bitrate'] > MIN_BITRATE, f'Bitrate {value["Bitrate"]} Мбіт/с <= {MIN_BITRATE}: {value}'

    def test_iperf3_server_started_without_errors(self, server):
        """Сервер піднімається без повідомлень про помилки."""
        assert not server, f'Помилка запуску iperf-сервера: {server}'
